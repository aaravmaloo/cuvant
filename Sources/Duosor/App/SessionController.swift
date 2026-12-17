import Foundation

/// Runs one session: takes spoken and typed requests and gives them to the agent.
@MainActor
final class SessionController {
    enum State: Equatable { case idle, connecting, ready, working }

    private(set) var state = State.idle {
        didSet {
            onStateChange(state)
            updateBar()
        }
    }
    private let onStateChange: (State) -> Void
    private let onError: (String) -> Void
    private var session: Session?
    private var lastActivity = ContinuousClock.now

    /// Everything that exists only while a session runs.
    @MainActor
    private final class Session {
        let environment: AppEnvironment
        let agent: Agent
        let bar: CommandBar
        let log: SessionLog
        var voice: VoiceInput?
        /// Requests typed while the brain is still starting wait for this.
        var agentStart: Task<Void, Error>?
        var idleTimer: Task<Void, Never>?

        init(environment: AppEnvironment, agent: Agent, bar: CommandBar, log: SessionLog) {
            self.environment = environment
            self.agent = agent
            self.bar = bar
            self.log = log
        }

        func tearDown() {
            idleTimer?.cancel()
            agentStart?.cancel()
            voice?.stop()
            agent.stop()
            bar.close()
        }
    }

    init(onStateChange: @escaping (State) -> Void, onError: @escaping (String) -> Void) {
        self.onStateChange = onStateChange
        self.onError = onError
    }

    /// Starts a session, or lets the user type in the one that is running.
    func activate() async {
        if let session { return session.bar.model.isTyping ? session.bar.stopTyping() : session.bar.startTyping() }
        do {
            let session = try makeSession()
            self.session = session
            state = .connecting
            session.bar.startTyping()
            let agentStart = Task { try await session.agent.start() }
            session.agentStart = agentStart
            async let voice: Void = startVoice(in: session)
            try await agentStart.value
            guard self.session === session else { return }
            if state == .connecting { state = .ready }
            session.idleTimer = Task { await self.stopWhenIdle(after: .seconds(session.environment.config.idleTimeoutSeconds)) }
            await voice
        } catch {
            stop(error: error.localizedDescription)
        }
    }

    func stop(error: String? = nil) {
        if let error { session?.log.write("stopped: \(error)") }
        session?.tearDown()
        session = nil
        state = .idle
        if let error { onError(error) }
    }

    private func makeSession() throws -> Session {
        let environment = try AppEnvironment.load()
        let agent = Agent(
            environment: environment,
            onAction: { [weak self] in self?.record("Action: \($0)") },
            onTitle: { [weak self] in self?.session?.bar.model.status = $0 },
            onDoubleEscape: { [weak self] in self?.stop() })
        let bar = CommandBar(canvas: agent.canvas, approval: agent.approval, actions: .init(
            submit: { [weak self] request in Task { await self?.handle(request) } },
            toggleMicrophone: { [weak self] in self?.toggleMicrophone() },
            stop: { [weak self] in self?.stop() }))
        lastActivity = .now
        return Session(environment: environment, agent: agent, bar: bar,
                       log: try SessionLog(directory: environment.logDirectory))
    }

    private func record(_ text: String) {
        lastActivity = .now
        session?.log.write(text)
    }

    @discardableResult
    private func handle(_ request: String) async -> String {
        guard let session else { return "stopped" }
        record("Request (\(Speed.current.rawValue)): \(request)")
        if state != .working { session.agent.acknowledge() }
        try? await session.agentStart?.value
        guard self.session === session else { return "stopped" }
        let isNew = !session.agent.isWorking
        if isNew { state = .working }
        let result = await session.agent.handle(request)
        guard self.session === session else { return "stopped" }
        if isNew { state = .ready }
        record("Result: \(result)")
        return result
    }

    private func stopWhenIdle(after timeout: Duration) async {
        while !Task.isCancelled {
            let deadline = lastActivity + timeout
            if state == .ready, deadline <= .now { return stop() }
            try? await Task.sleep(for: max(.seconds(1), deadline - .now))
        }
    }

    // MARK: Voice

    private func toggleMicrophone() {
        guard let session else { return }
        if let voice = session.voice {
            voice.stop()
            session.voice = nil
            updateBar()
        } else {
            Task { await startVoice(in: session) }
        }
    }

    /// Typed requests keep working when this fails.
    private func startVoice(in session: Session) async {
        let voice = VoiceInput(apiKey: session.environment.geminiAPIKey) { [weak self] in self?.receive($0) }
        session.voice = voice
        do {
            try await voice.start(config: session.environment.config, instruction: session.environment.voiceInstruction)
        } catch {
            guard self.session === session, session.voice === voice else { return }
            voiceFailed(error.localizedDescription)
        }
        // The session or the microphone may have been stopped while it was connecting.
        if self.session !== session || session.voice !== voice { voice.stop() }
        updateBar()
    }

    private func voiceFailed(_ reason: String) {
        record("Microphone off: \(reason)")
        session?.voice?.stop()
        session?.voice = nil
        session?.agent.show("The microphone is off: \(reason) You can still type.")
        updateBar()
    }

    private func receive(_ event: VoiceInput.Event) {
        guard let session else { return }
        switch event {
        case .heard(let text):
            lastActivity = .now
            session.bar.model.status = text
        case .request(let request, let call):
            let voice = session.voice
            Task {
                let result = await handle(request)
                voice?.report(result, for: call)
            }
        case .stopRequested: session.agent.interrupt(reason: "Stopped.")
        case .answered(let text):
            record("Answer: \(text)")
            if !session.agent.isWorking { session.agent.show(text) }
            updateBar()
        case .closed(let reason): voiceFailed(reason)
        }
    }

    private func updateBar() {
        guard let session else { return }
        let model = session.bar.model
        model.isMicrophoneOn = session.voice != nil
        model.isWorking = state == .working
        model.status = switch state {
        case .idle, .connecting: "Starting…"
        case .ready: session.voice == nil ? "Type a request" : "Listening"
        case .working: "Working"
        }
    }
}

import Foundation

/// The brain together with everything it uses to see, act and write on the screen.
@MainActor
final class Agent {
    private let environment: AppEnvironment
    private let catalog = AppCatalog.installed()
    private let overlay: ScreenOverlay
    private let userInput: UserInputMonitor
    private let desktop: DesktopOperator
    private let brain: ComputerBrain
    /// The question that is open, which the badge shows.
    let approval: Approval
    private var hideAnswer: Task<Void, Never>?

    var isWorking: Bool { brain.isWorking }

    init(environment: AppEnvironment, onAction: @escaping (String) -> Void, onWords: @escaping (String) -> Void = { _ in },
         onTitle: @escaping (String) -> Void = { _ in }, onDoubleEscape: @escaping () -> Void) {
        self.environment = environment
        let config = environment.config
        let overlay = ScreenOverlay(config: config)
        let approval = Approval(config: config)
        let userInput = UserInputMonitor(config: config, onDoubleEscape: onDoubleEscape)
        let desktop = DesktopOperator(
            config: config, catalog: catalog, overlay: overlay, userInput: userInput,
            judge: ApprovalJudge(apiKey: environment.geminiAPIKey, instruction: environment.approvalInstruction, config: config),
            confirm: { question, severity in
                onAction("waiting for approval (\(severity.rawValue)): \(question.title)")
                let allowed = await approval.ask(question, severity: severity)
                onAction(allowed ? "allowed" : "not allowed")
                return allowed
            },
            onAction: onAction)
        brain = ComputerBrain(
            config: config,
            onWords: { words in
                overlay.write(words, isFinished: false)
                onWords(words)
            },
            onSketch: { command in
                if case .success(.title(let title)) = command { return onTitle(title) }
                desktop.draw(command)
            },
            act: { await desktop.perform($0) })
        self.overlay = overlay
        self.approval = approval
        self.userInput = userInput
        self.desktop = desktop
    }

    func start() async throws {
        try userInput.start()
        try await brain.start(instruction: environment.brainInstruction(for: catalog), codexConfig: environment.codexConfig)
    }

    /// Shows the request is being worked on, before the brain is ready for it.
    func acknowledge() {
        hideAnswer?.cancel()
        overlay.startThinking()
    }

    /// Returns the answer, which is also written on the screen. A request during a task is added to that task.
    func handle(_ request: String) async -> String {
        guard !brain.isWorking else {
            do {
                desktop.request += "\n" + request
                try await brain.steer(request)
                return "Passed on to the task in progress."
            } catch { return "failed: \(error.localizedDescription)" }
        }
        desktop.request = request
        acknowledge()
        let answer = await brain.run(request, speed: .current) { await self.desktop.look() }
        show(answer)
        // A drawing can be the whole answer.
        return answer.isEmpty ? "done" : answer
    }

    /// Writes under the badge for a while.
    func show(_ text: String) {
        overlay.write(text, isFinished: true)
        hideAnswer?.cancel()
        hideAnswer = Task { [overlay, environment] in
            try? await Task.sleep(for: .seconds(environment.config.answerSeconds))
            if !Task.isCancelled { overlay.hideCursor() }
        }
    }

    var canvas: Canvas { overlay.canvas }

    func interrupt(reason: String) {
        approval.refuse()
        desktop.stopDrawing()
        brain.interrupt(reason: reason)
    }

    func stop() {
        hideAnswer?.cancel()
        approval.refuse()
        desktop.stopDrawing()
        brain.stop()
        userInput.stop()
        overlay.close()
    }
}

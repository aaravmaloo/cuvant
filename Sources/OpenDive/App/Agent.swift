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
    private let confirmation = ConfirmationPanel()
    private var hideAnswer: Task<Void, Never>?

    var isWorking: Bool { brain.isWorking }

    init(environment: AppEnvironment, onAction: @escaping (String) -> Void, onWords: @escaping (String) -> Void = { _ in },
         onDoubleEscape: @escaping () -> Void) {
        self.environment = environment
        let config = environment.config
        let overlay = ScreenOverlay(config: config)
        let userInput = UserInputMonitor(config: config, onDoubleEscape: onDoubleEscape)
        let desktop = DesktopOperator(
            config: config, catalog: catalog, overlay: overlay, userInput: userInput,
            confirm: { [confirmation] request in
                onAction("waiting for approval: \(request)")
                let allowed = await confirmation.ask(request)
                onAction(allowed ? "allowed" : "not allowed")
                return allowed
            },
            onAction: onAction)
        brain = ComputerBrain(
            config: config,
            onWords: { words in
                overlay.write(words)
                onWords(words)
            },
            act: { await desktop.perform($0) })
        self.overlay = overlay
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
                try await brain.steer(request)
                return "Passed on to the task in progress."
            } catch { return "failed: \(error.localizedDescription)" }
        }
        acknowledge()
        let answer = await brain.run(request) { await self.desktop.look() }
        show(answer)
        return answer
    }

    /// Writes beside the cursor for a while.
    func show(_ text: String) {
        overlay.write(text)
        hideAnswer?.cancel()
        hideAnswer = Task { [overlay, environment] in
            try? await Task.sleep(for: .seconds(environment.config.answerSeconds))
            if !Task.isCancelled { overlay.clear() }
        }
    }

    func interrupt(reason: String) {
        confirmation.dismiss()
        brain.interrupt(reason: reason)
    }

    func stop() {
        hideAnswer?.cancel()
        confirmation.dismiss()
        brain.stop()
        userInput.stop()
        overlay.close()
    }
}

import AppKit

/// Carries out the brain's actions: checks each one, asks the user when needed, and reports with a screenshot.
@MainActor
final class DesktopOperator {
    private static let keyboardPoll = Duration.milliseconds(100)
    private static let pagePoll = Duration.milliseconds(100)

    private let config: AppConfig
    private let executor: ActionExecutor
    private let gate: SafetyGate
    private let screen: ScreenCapture
    private let overlay: ScreenOverlay
    private let pen: Pen
    private let userInput: UserInputMonitor
    private let judge: ApprovalJudge
    private let confirm: (ApprovalQuestion, Severity) async -> Bool
    private let onAction: (String) -> Void
    private var latestScreenshot: Screenshot?
    /// What the user wants, in their words. It tells the judge which steps they already agreed to.
    var request = ""
    private var lastTyped = ""
    /// A page that took too long is not waited for again.
    private var slowPage: URL?
    private var windowsInScreenshot = WindowMap(windows: [])

    init(config: AppConfig, catalog: AppCatalog, overlay: ScreenOverlay, userInput: UserInputMonitor, judge: ApprovalJudge,
         confirm: @escaping (ApprovalQuestion, Severity) async -> Bool, onAction: @escaping (String) -> Void) {
        self.config = config
        executor = ActionExecutor(config: config, catalog: catalog) { try await userInput.waitForQuietMouse() }
        gate = SafetyGate(config: config)
        screen = ScreenCapture(config: config)
        self.overlay = overlay
        pen = Pen(canvas: overlay.canvas)
        self.userInput = userInput
        self.judge = judge
        self.confirm = confirm
        self.onAction = onAction
    }

    /// The screen right now, for the start of a request.
    func look() async -> ActResult { await report([], waitUntilStill: false) }

    /// Draws on the canvas. Positions refer to the screenshot the brain last saw.
    func draw(_ command: Result<SketchCommand, Error>) {
        guard let latestScreenshot else { return }
        switch command {
        case .success(let command): pen.draw(command.placed(on: latestScreenshot))
        case .failure(let error): pen.note(error)
        }
    }

    func stopDrawing() { pen.stop() }

    func perform(_ calls: [DesktopAction.Arguments]) async -> ActResult {
        var results: [String] = []
        for (index, call) in calls.enumerated() {
            let number = index + 1
            do {
                let action = try DesktopAction(call, screenshot: latestScreenshot)
                onAction(action.summary)
                results.append("\(number). \(try await perform(action))")
            } catch is CancellationError {
                return ActResult(text: "cancelled by the user", screenshot: nil)
            } catch {
                onAction("failed: \(error.localizedDescription)")
                results.append("\(number). failed: \(error.localizedDescription)")
                if number < calls.count { results.append("The remaining actions were skipped.") }
                break
            }
        }
        results += await pen.finish().map { "Not drawn: \($0)" }
        return await report(results, waitUntilStill: !calls.isEmpty)
    }

    private func perform(_ action: DesktopAction) async throws -> String {
        try checkScreenshotStillHolds(for: action, at: nil)
        try await executor.prepareKeyboard(for: action)
        let point = try await executor.point(of: action)
        if let point { await overlay.moveCursor(to: point) }
        let target = try await executor.target(of: action)
        switch gate.evaluate(action, target: target, typed: lastTyped) {
        case .allow: break
        case .refuse(let reason): throw CuvantError(reason)
        case .judge(let question):
            let severity = await severity(of: action, question, target: target)
            if severity != .none { try await askUser(question, severity) }
        case .ask(let question): try await askUser(question, .medium)
        }
        remember(action, target: target)
        try Task.checkCancellation()
        try checkScreenshotStillHolds(for: action, at: point)
        // While the user types a request, keys would end up in the command bar.
        while action.usesKeyboard, NSApp.keyWindow != nil { try await Task.sleep(for: Self.keyboardPoll) }
        guard point != nil else { return try await executor.perform(action) }
        overlay.showClick()
        // The brain cannot see Cuvant's own windows, so its clicks go through them.
        let clickable = NSApp.windows.filter { !$0.ignoresMouseEvents }
        clickable.forEach { $0.ignoresMouseEvents = true }
        defer { clickable.forEach { $0.ignoresMouseEvents = false } }
        return try await executor.perform(action)
    }

    /// Asks the user when Gemini cannot be reached.
    private func severity(of action: DesktopAction, _ question: ApprovalQuestion, target: ActionTarget) async -> Severity {
        let isClick = action.point != nil || !target.label.isEmpty
        let step = ApprovalJudge.Step(
            request: request, app: target.appName, step: action.summary, label: target.label, purpose: question.title,
            typed: isClick ? "" : question.detail)
        do {
            let severity = try await judge.severity(of: step)
            onAction("Gemini rates “\(question.title)” as \(severity.rawValue)")
            return severity
        } catch {
            onAction("Gemini could not rate this step: \(error.localizedDescription)")
            return .medium
        }
    }

    private func askUser(_ question: ApprovalQuestion, _ severity: Severity) async throws {
        let clicks = userInput.clicks.count
        let allowed = await confirm(question, severity)
        // Answering can itself be a click.
        userInput.forgetClicks(after: clicks)
        try Task.checkCancellation()
        guard allowed else { throw CuvantError("The user did not allow this.") }
    }

    /// Keeps what Return would submit, but never a password.
    private func remember(_ action: DesktopAction, target: ActionTarget) {
        switch action {
        case .typeText(let text): lastTyped = target.isSecureField ? "" : text
        case .pressKeys(let combo, _) where combo.isReturn: lastTyped = ""
        default: break
        }
    }

    /// The user can keep working. Their clicks matter only if they changed what this action relies on.
    private func checkScreenshotStillHolds(for action: DesktopAction, at point: CGPoint?) throws {
        guard !userInput.clicks.isEmpty else { return }
        if action.usesKeyboard {
            throw CuvantError("The user clicked, so the keyboard focus may have moved. Check the new screenshot.")
        }
        guard let point else { return }
        let window = windowsInScreenshot.window(at: point)
        let userClickedThere = userInput.clicks.contains { window?.bounds.contains($0) ?? true }
        if userClickedThere || WindowMap.current().window(at: point) != window {
            throw CuvantError("The user is using this window. Check the new screenshot before going on.")
        }
    }

    /// Pages such as Gmail look finished but empty for seconds, while the browser knows they are still loading.
    private func waitForPage() async throws {
        let deadline = ContinuousClock.now + .seconds(config.pageLoadSeconds)
        slowPage = nil
        while let page = await executor.loadingPage() {
            guard ContinuousClock.now < deadline else { return slowPage = page }
            try await Task.sleep(for: Self.pagePoll)
        }
    }

    private func report(_ results: [String], waitUntilStill: Bool) async -> ActResult {
        do {
            userInput.forgetClicks()
            let before = await executor.situation()
            var screenshot = waitUntilStill
                ? try await screen.captureWhenStill(around: before.windowCenter)
                : try await screen.capture(around: before.windowCenter)
            if waitUntilStill, let page = await executor.loadingPage(), page != slowPage {
                try await waitForPage()
                screenshot = try await screen.captureWhenStill(around: before.windowCenter)
            }
            let loading = await executor.loadingPage() == nil
                ? nil : "The web page is still loading, so parts of it are missing."
            let changes = latestScreenshot.flatMap { ScreenChanges.describe(from: $0, to: screenshot) }
            latestScreenshot = screenshot
            windowsInScreenshot = .current()
            let size = "Screenshot: \(Int(screenshot.pixelSize.width))x\(Int(screenshot.pixelSize.height)) pixels"
            let situation = await executor.situation().description
            let check = results.isEmpty ? [] : [changes, ActTool.checkReminder].compactMap(\.self)
            let lines = results + [situation, loading, size].compactMap(\.self) + check
            return ActResult(text: lines.joined(separator: "\n"), screenshot: screenshot)
        } catch {
            return ActResult(text: (results + ["No screenshot: \(error.localizedDescription)"]).joined(separator: "\n"),
                             screenshot: nil)
        }
    }
}

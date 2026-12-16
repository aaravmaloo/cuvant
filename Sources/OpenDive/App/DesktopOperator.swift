import AppKit

/// Carries out the brain's actions: checks each one, asks the user when needed, and reports with a screenshot.
@MainActor
final class DesktopOperator {
    private static let keyboardPoll = Duration.milliseconds(100)

    private let executor: ActionExecutor
    private let gate: SafetyGate
    private let screen: ScreenCapture
    private let overlay: ScreenOverlay
    private let userInput: UserInputMonitor
    private let confirm: (String) async -> Bool
    private let onAction: (String) -> Void
    private var latestScreenshot: Screenshot?
    private var windowsInScreenshot = WindowMap(windows: [])

    init(config: AppConfig, catalog: AppCatalog, overlay: ScreenOverlay, userInput: UserInputMonitor,
         confirm: @escaping (String) async -> Bool, onAction: @escaping (String) -> Void) {
        executor = ActionExecutor(config: config, catalog: catalog) { try await userInput.waitForQuietMouse() }
        gate = SafetyGate(config: config)
        screen = ScreenCapture(config: config)
        self.overlay = overlay
        self.userInput = userInput
        self.confirm = confirm
        self.onAction = onAction
    }

    /// The screen right now, for the start of a request.
    func look() async -> ActResult { await report([], waitUntilStill: false) }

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
        return await report(results, waitUntilStill: !calls.isEmpty)
    }

    private func perform(_ action: DesktopAction) async throws -> String {
        switch action {
        case .draw(let drawing):
            overlay.draw(drawing)
            return "drawn"
        case .clearDrawings:
            overlay.clearDrawings()
            return "cleared"
        default: break
        }
        try checkScreenshotStillHolds(for: action, at: nil)
        try await executor.prepareKeyboard(for: action)
        let point = try await executor.point(of: action)
        if let point { await overlay.moveCursor(to: point) }
        switch gate.evaluate(action, target: try await executor.target(of: action)) {
        case .allow: break
        case .refuse(let reason): throw OpenDiveError(reason)
        case .confirm(let request):
            let clicks = userInput.clicks.count
            let allowed = await confirm(request)
            // Answering is itself a click.
            userInput.forgetClicks(after: clicks)
            try Task.checkCancellation()
            guard allowed else { throw OpenDiveError("The user did not allow this.") }
        }
        try Task.checkCancellation()
        try checkScreenshotStillHolds(for: action, at: point)
        // While the user types a request, keys would end up in the command bar.
        while action.usesKeyboard, NSApp.keyWindow != nil { try await Task.sleep(for: Self.keyboardPoll) }
        guard point != nil else { return try await executor.perform(action) }
        overlay.showClick()
        // The brain cannot see OpenDive's own windows, so its clicks go through them.
        let clickable = NSApp.windows.filter { !$0.ignoresMouseEvents }
        clickable.forEach { $0.ignoresMouseEvents = true }
        defer { clickable.forEach { $0.ignoresMouseEvents = false } }
        return try await executor.perform(action)
    }

    /// The user can keep working. Their clicks matter only if they changed what this action relies on.
    private func checkScreenshotStillHolds(for action: DesktopAction, at point: CGPoint?) throws {
        guard !userInput.clicks.isEmpty else { return }
        if action.usesKeyboard {
            throw OpenDiveError("The user clicked, so the keyboard focus may have moved. Check the new screenshot.")
        }
        guard let point else { return }
        let window = windowsInScreenshot.window(at: point)
        let userClickedThere = userInput.clicks.contains { window?.bounds.contains($0) ?? true }
        if userClickedThere || WindowMap.current().window(at: point) != window {
            throw OpenDiveError("The user is using this window. Check the new screenshot before going on.")
        }
    }

    private func report(_ results: [String], waitUntilStill: Bool) async -> ActResult {
        do {
            userInput.forgetClicks()
            let before = await executor.situation()
            let screenshot = waitUntilStill
                ? try await screen.captureWhenStill(around: before.windowCenter)
                : try await screen.capture(around: before.windowCenter)
            let changes = latestScreenshot.flatMap { ScreenChanges.describe(from: $0, to: screenshot) }
            latestScreenshot = screenshot
            windowsInScreenshot = .current()
            let size = "Screenshot: \(Int(screenshot.pixelSize.width))x\(Int(screenshot.pixelSize.height)) pixels"
            let situation = await executor.situation().description
            let check = results.isEmpty ? [] : [changes, ActTool.checkReminder].compactMap(\.self)
            return ActResult(text: (results + [situation, size] + check).joined(separator: "\n"), screenshot: screenshot)
        } catch {
            return ActResult(text: (results + ["No screenshot: \(error.localizedDescription)"]).joined(separator: "\n"),
                             screenshot: nil)
        }
    }
}

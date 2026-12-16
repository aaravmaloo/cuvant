import AppKit
import AVFoundation

/// `OpenDive --diagnose` checks permissions, capture, audio and real mouse and keyboard input on this Mac.
/// Nothing leaves the machine. It briefly moves the pointer and types into its own test window.
@MainActor
enum Diagnostics {
    private static let audioSeconds = 2

    static func run() async {
        setlinebuf(stdout)
        print("screen recording: \(CGPreflightScreenCaptureAccess())  accessibility: \(AXIsProcessTrusted())  "
            + "microphone: \(AVCaptureDevice.authorizationStatus(for: .audio) == .authorized)")
        do {
            let config = try AppEnvironment.load().config
            let catalog = AppCatalog.installed()
            print("config: brain \(config.brainModel), voice \(config.voiceModel)")
            print("apps: \(catalog.listedNames.count), default browser \(AppCatalog.defaultBrowser)")
            let executor = ActionExecutor(config: config, catalog: catalog)
            await check("screen") { try await screen(config, executor) }
            await check("input") { try await input(config, executor) }
            await check("audio") { try await audio() }
        } catch {
            print("config: \(error.localizedDescription)")
        }
    }

    private static func check(_ name: String, _ body: () async throws -> String) async {
        do { print("\(name): \(try await body())") } catch { print("\(name): failed, \(error.localizedDescription)") }
    }

    private static func screen(_ config: AppConfig, _ executor: ActionExecutor) async throws -> String {
        let capture = ScreenCapture(config: config)
        let center = await executor.situation().windowCenter
        let began = ContinuousClock.now
        let shot = try await capture.capture(around: center)
        let single = ContinuousClock.now - began
        _ = try await capture.captureWhenStill(around: center)
        return "\(Int(shot.pixelSize.width))x\(Int(shot.pixelSize.height)), \(shot.jpeg.count / 1024) KB, "
            + "display \(shot.displayBounds), one shot \(single), until still \(ContinuousClock.now - began - single)"
    }

    /// Clicks and types with the same events the brain uses, and checks they arrive and are not mistaken for the user's.
    private static func input(_ config: AppConfig, _ executor: ActionExecutor) async throws -> String {
        let userInput = UserInputMonitor(config: config) {}
        try userInput.start()
        defer { userInput.stop() }

        let fields = [NSTextField(string: "first"), NSTextField(string: "old text")]
        let stack = NSStackView(views: fields)
        stack.orientation = .vertical
        stack.edgeInsets = NSEdgeInsets(top: 20, left: 20, bottom: 20, right: 20)
        fields.forEach { $0.widthAnchor.constraint(equalToConstant: 320).isActive = true }
        let window = NSWindow(contentRect: .zero, styleMask: [.titled], backing: .buffered, defer: false)
        window.title = "OpenDive input test"
        window.contentView = stack
        window.setContentSize(stack.fittingSize)
        window.center()
        window.level = .floating
        window.makeKeyAndOrderFront(nil)
        NSApp.activate()
        defer { window.orderOut(nil) }
        try await Task.sleep(for: .milliseconds(500))

        let frame = window.convertToScreen(fields[1].convert(fields[1].bounds, to: nil))
        // AppKit measures from the bottom of the first screen, CGEvent from its top.
        let point = CGPoint(x: frame.midX, y: NSScreen.screens[0].frame.height - frame.midY)
        let text = "Hello, wörld 👋 123"
        _ = try await executor.perform(.click(point, rightButton: false, count: 1, modifiers: [], purpose: "test"))
        try await Task.sleep(for: .milliseconds(200))
        // This process has no Edit menu, so cmd+a would not work here. Select by keyboard instead.
        _ = try await executor.perform(.pressKeys(KeyCombo("cmd+right"), purpose: "test"))
        _ = try await executor.perform(.pressKeys(KeyCombo("cmd+shift+left"), purpose: "test"))
        try await Task.sleep(for: .milliseconds(200))
        // Text fields accept several characters in one key press, but apps such as Calculator do not.
        var keyPresses = 0
        let keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { keyPresses += 1; return $0 }
        defer { keyMonitor.map(NSEvent.removeMonitor) }
        _ = try await executor.perform(.typeText(text))
        try await Task.sleep(for: .milliseconds(400))
        let typed = fields[1].currentEditor()?.string ?? fields[1].stringValue
        guard typed == text else { throw OpenDiveError("typed “\(text)” but the field contains “\(typed)”") }
        guard keyPresses == text.count else {
            throw OpenDiveError("\(text.count) characters arrived as \(keyPresses) key presses")
        }
        return "click, shortcuts and typing ok, clicks by hand: \(userInput.clicks.count)"
    }

    private static func audio() async throws -> String {
        // Opening the microphone without permission blocks until the user answers the macOS prompt.
        guard AVCaptureDevice.authorizationStatus(for: .audio) == .authorized else { return "skipped, no permission" }
        let lock = NSLock()
        var bytes = 0
        let microphone = Microphone { data in lock.withLock { bytes += data.count } }
        try microphone.start()
        defer { microphone.stop() }
        try await Task.sleep(for: .seconds(audioSeconds))
        return "\(lock.withLock { bytes }) bytes in \(audioSeconds)s, about \(audioSeconds * 32_000) expected"
    }
}

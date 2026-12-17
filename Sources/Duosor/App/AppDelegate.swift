import AppKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let statusLine = NSMenuItem(title: "", action: nil, keyEquivalent: "")
    private let startItem = NSMenuItem(title: "", action: #selector(activate), keyEquivalent: " ")
    private let stopItem = NSMenuItem(title: "Stop", action: #selector(stopSession), keyEquivalent: "")
    private let speedItems = Speed.allCases.map { speed in
        let item = NSMenuItem(title: speed.title, action: #selector(chooseSpeed), keyEquivalent: "")
        item.representedObject = speed
        item.subtitle = speed.explanation
        item.image = NSImage(systemSymbolName: speed.symbol, accessibilityDescription: nil)
        return item
    }
    private var hotKey: HotKey?
    private var onboarding: OnboardingWindow?
    private lazy var controller = SessionController(
        onStateChange: { [weak self] in self?.show($0) },
        onError: { [weak self] in self?.showError($0) })

    func applicationDidFinishLaunching(_ notification: Notification) {
        startItem.target = self
        startItem.keyEquivalentModifierMask = .control
        stopItem.target = self
        let menu = NSMenu()
        menu.autoenablesItems = false
        let stopHint = NSMenuItem(title: "Press Esc twice to stop", action: nil, keyEquivalent: "")
        stopHint.isEnabled = false
        speedItems.forEach { $0.target = self }
        menu.delegate = self
        let setUpItem = NSMenuItem(title: "Set Up Duosor…", action: #selector(setUp), keyEquivalent: "")
        setUpItem.target = self
        let quitItem = NSMenuItem(title: "Quit Duosor", action: #selector(NSApplication.terminate), keyEquivalent: "q")
        menu.items = [statusLine, .separator(), startItem, stopItem, stopHint, .separator(), .sectionHeader(title: "Speed")]
            + speedItems + [.separator(), setUpItem, quitItem]
        statusLine.isEnabled = false
        statusItem.menu = menu
        show(.idle)
        hotKey = (try? KeyCombo("ctrl+space")).map { HotKey($0) { [weak self] in self?.activate() } }
        NSApp.mainMenu = .duosor
        if let step = OnboardingStep.firstUnfinished(.current) { openOnboarding(at: step) }
    }

    func applicationWillTerminate(_ notification: Notification) { controller.stop() }

    /// The speed can also have been changed on the badge.
    func menuNeedsUpdate(_ menu: NSMenu) {
        for item in speedItems { item.state = item.representedObject as? Speed == .current ? .on : .off }
    }

    @objc private func chooseSpeed(_ item: NSMenuItem) {
        guard let speed = item.representedObject as? Speed else { return }
        Speed.current = speed
    }

    @objc private func stopSession() { controller.stop() }

    @objc private func activate() {
        if let onboarding { return onboarding.shortcutPressed() }
        if controller.state == .idle, let step = OnboardingStep.firstUnfinished(.current) { return openOnboarding(at: step) }
        Task { await controller.activate() }
    }

    @objc private func setUp() { openOnboarding(at: .firstUnfinished(.current) ?? .welcome) }

    private func openOnboarding(at step: OnboardingStep) {
        if let onboarding { return onboarding.show() }
        controller.stop()
        do {
            onboarding = OnboardingWindow(
                step: step, config: try .load(),
                onFinish: { [weak self] in Task { await self?.controller.activate() } },
                onClose: { [weak self] in self?.onboarding = nil })
            onboarding?.show()
        } catch { showError(error.localizedDescription) }
    }

    private func show(_ state: SessionController.State) {
        let (title, symbol) = switch state {
        case .idle: ("Not running", "circle.dashed")
        case .connecting: ("Starting…", "ellipsis.circle")
        case .ready: ("Ready", "cursorarrow.rays")
        case .working: ("Working", "cursorarrow.motionlines")
        }
        statusLine.title = title
        startItem.title = state == .idle ? "Start" : "Type a request"
        stopItem.isEnabled = state != .idle
        statusItem.button?.image = NSImage(systemSymbolName: symbol, accessibilityDescription: "Duosor: \(title)")
    }

    private func showError(_ message: String) {
        let alert = NSAlert()
        alert.messageText = "Duosor stopped"
        alert.informativeText = message
        NSApp.activate()
        alert.runModal()
    }
}

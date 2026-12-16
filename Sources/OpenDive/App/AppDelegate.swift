import AppKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let statusLine = NSMenuItem(title: "", action: nil, keyEquivalent: "")
    private let startItem = NSMenuItem(title: "", action: #selector(activate), keyEquivalent: " ")
    private let stopItem = NSMenuItem(title: "Stop", action: #selector(stopSession), keyEquivalent: "")
    private var hotKey: HotKey?
    private lazy var controller = SessionController(
        onStateChange: { [weak self] in self?.show($0) },
        onError: { [weak self] in self?.showError($0) })

    func applicationDidFinishLaunching(_ notification: Notification) {
        startItem.target = self
        startItem.keyEquivalentModifierMask = .control
        stopItem.target = self
        let menu = NSMenu()
        menu.autoenablesItems = false
        menu.items = [
            statusLine, .separator(), startItem, stopItem,
            NSMenuItem(title: "Press Esc twice to stop", action: nil, keyEquivalent: ""), .separator(),
            NSMenuItem(title: "Quit OpenDive", action: #selector(NSApplication.terminate), keyEquivalent: "q"),
        ]
        statusLine.isEnabled = false
        menu.items[4].isEnabled = false
        statusItem.menu = menu
        show(.idle)
        hotKey = (try? KeyCombo("ctrl+space")).map { HotKey($0) { [weak self] in self?.activate() } }
        Task { _ = await Permissions.requestMissing() }
    }

    func applicationWillTerminate(_ notification: Notification) { controller.stop() }

    @objc private func stopSession() { controller.stop() }

    @objc private func activate() {
        Task {
            let missing = controller.state == .idle ? await Permissions.requestMissing() : []
            guard missing.isEmpty else {
                return showError("Allow \(missing.formatted()) for OpenDive in System Settings > "
                    + "Privacy & Security, then reopen OpenDive.")
            }
            await controller.activate()
        }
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
        statusItem.button?.image = NSImage(systemSymbolName: symbol, accessibilityDescription: "OpenDive: \(title)")
    }

    private func showError(_ message: String) {
        let alert = NSAlert()
        alert.messageText = "OpenDive stopped"
        alert.informativeText = message
        NSApp.activate()
        alert.runModal()
    }
}

import AppKit
import SwiftUI

/// The set-up window. While it is open, Cuvant also shows up in the Dock and the app switcher.
@MainActor
final class OnboardingWindow: NSObject, NSWindowDelegate {
    private let window: NSWindow
    private let model: OnboardingModel
    private let onClose: () -> Void

    init(step: OnboardingStep, config: AppConfig, onFinish: @escaping () -> Void, onClose: @escaping () -> Void) {
        self.onClose = onClose
        model = OnboardingModel(step: step, config: config)
        window = NSWindow(contentRect: CGRect(origin: .zero, size: OnboardingView.size),
                          styleMask: [.titled, .closable, .miniaturizable, .fullSizeContentView], backing: .buffered, defer: false)
        super.init()
        model.onFinish = { [weak self] in
            self?.window.close()
            onFinish()
        }
        model.onReturn = { [weak self] in self?.show() }
        window.title = "Set Up Cuvant"
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isMovableByWindowBackground = true
        window.isReleasedWhenClosed = false
        let view = NSHostingView(rootView: OnboardingView(model: model))
        // The picture goes up behind the title bar.
        view.safeAreaRegions = []
        window.contentView = view
        window.delegate = self
        window.center()
        OnboardingStep.Progress.markStarted()
    }

    func show() {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
    }

    /// Control+Space goes to the practice screen instead of starting a session.
    func shortcutPressed() {
        show()
        if model.step == .practice { model.hasPressedShortcut = true }
    }

    func windowWillClose(_ notification: Notification) {
        model.isInFront = false
        model.stop()
        NSApp.setActivationPolicy(.accessory)
        onClose()
    }

    func windowDidBecomeKey(_ notification: Notification) { model.isInFront = true }
    func windowDidResignKey(_ notification: Notification) { model.isInFront = false }
}

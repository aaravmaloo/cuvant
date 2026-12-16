import AppKit

/// Asks before a sensitive action without taking focus from the app being controlled.
@MainActor
final class ConfirmationPanel {
    private static let width = 420.0
    private static let topMargin = 80.0

    private var panel: NSPanel?
    private var answer: CheckedContinuation<Bool, Never>?

    func ask(_ request: String) async -> Bool {
        show(request)
        return await withCheckedContinuation { answer = $0 }
    }

    func dismiss() { resolve(false) }

    private func show(_ request: String) {
        let title = NSTextField(labelWithString: "Allow OpenDive to do this?")
        title.font = .boldSystemFont(ofSize: NSFont.systemFontSize)
        let detail = NSTextField(wrappingLabelWithString: request)
        detail.maximumNumberOfLines = 6
        detail.lineBreakMode = .byTruncatingTail
        detail.preferredMaxLayoutWidth = Self.width - 32

        let deny = NSButton(title: "Don’t Allow", target: self, action: #selector(denyClicked))
        let allow = NSButton(title: "Allow", target: self, action: #selector(allowClicked))
        let buttons = NSStackView(views: [deny, allow])

        let stack = NSStackView(views: [title, detail, buttons])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 12
        stack.edgeInsets = NSEdgeInsets(top: 16, left: 16, bottom: 16, right: 16)

        let panel = NSPanel(contentRect: .zero, styleMask: [.titled, .nonactivatingPanel, .fullSizeContentView],
                            backing: .buffered, defer: false)
        panel.titlebarAppearsTransparent = true
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.isReleasedWhenClosed = false
        panel.contentView = stack
        panel.setContentSize(NSSize(width: Self.width, height: stack.fittingSize.height))
        if let screen = NSScreen.screens.first?.visibleFrame {
            panel.setFrameTopLeftPoint(NSPoint(x: screen.midX - Self.width / 2, y: screen.maxY - Self.topMargin))
        }
        panel.orderFrontRegardless()
        self.panel = panel
    }

    @objc private func allowClicked() { resolve(true) }
    @objc private func denyClicked() { resolve(false) }

    private func resolve(_ allowed: Bool) {
        panel?.close()
        panel = nil
        answer?.resume(returning: allowed)
        answer = nil
    }
}

import AppKit
import SwiftUI

/// Click-through windows over every display. Screenshots leave them out, so the brain never sees them.
@MainActor
final class ScreenOverlay {
    private static let startOffset = 28.0

    private let model = OverlayModel()
    private let glide: Duration
    private var panels: [NSPanel] = []
    private var displayObserver: NSObjectProtocol?

    init(config: AppConfig) {
        glide = .milliseconds(config.cursorGlideMilliseconds)
        buildPanels()
        displayObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in MainActor.assumeIsolated { self?.buildPanels() } }
    }

    func close() {
        displayObserver.map(NotificationCenter.default.removeObserver)
        panels.forEach { $0.close() }
        panels = []
    }

    /// Reacts to a request at once, before the brain has answered.
    func startThinking() {
        if model.cursor == nil, let mouse = CGEvent(source: nil)?.location {
            model.cursor = CGPoint(x: mouse.x + Self.startOffset, y: mouse.y + Self.startOffset)
        }
        model.words = ""
        model.drawings = []
        model.isThinking = true
    }

    func write(_ words: String) {
        model.isThinking = false
        model.words = words
        if model.cursor == nil { model.cursor = CGEvent(source: nil)?.location }
    }

    func moveCursor(to point: CGPoint) async {
        guard model.cursor != point else { return }
        model.cursor = point
        try? await Task.sleep(for: glide)
    }

    func showClick() { model.clicks += 1 }
    func draw(_ drawing: Drawing) { model.drawings.append(drawing) }
    func clearDrawings() { model.drawings = [] }

    func clear() {
        model.cursor = nil
        model.words = ""
        model.isThinking = false
        model.drawings = []
    }

    private func buildPanels() {
        panels.forEach { $0.close() }
        panels = NSScreen.screens.map { screen in
            let panel = NSPanel(contentRect: screen.frame, styleMask: [.borderless, .nonactivatingPanel],
                                backing: .buffered, defer: false)
            panel.isOpaque = false
            panel.backgroundColor = .clear
            panel.hasShadow = false
            panel.ignoresMouseEvents = true
            panel.isReleasedWhenClosed = false
            panel.level = .statusBar
            panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
            panel.contentView = NSHostingView(rootView: OverlayView(
                model: model, bounds: Self.globalBounds(of: screen), glide: glide))
            panel.setFrame(screen.frame, display: true)
            panel.orderFrontRegardless()
            return panel
        }
    }

    /// AppKit measures from the bottom of the first screen, the overlay and CGEvent from its top.
    private static func globalBounds(of screen: NSScreen) -> CGRect {
        let frame = screen.frame
        return CGRect(x: frame.minX, y: NSScreen.screens[0].frame.maxY - frame.maxY,
                      width: frame.width, height: frame.height)
    }
}

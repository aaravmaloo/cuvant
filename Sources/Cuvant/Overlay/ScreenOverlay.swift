import AppKit
import SwiftUI

/// Click-through windows over every display: the canvas, and above it the cursor and the answer.
/// Screenshots include only the canvas, so the brain can look at what it drew.
@MainActor
final class ScreenOverlay {
    nonisolated static let canvasTitle = "Cuvant canvas"
    private static let startOffset = 28.0
    private static let fullLeanDistance = 300.0
    private static let maxLean = 14.0
    private static let fadeTime = Duration.milliseconds(250)
    /// Leaves room for the badge.
    private static let answerTop = 74.0

    let canvas = Canvas()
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
        hideCursor()
        let closing = panels
        panels = []
        Task {
            try? await Task.sleep(for: Self.fadeTime)
            closing.forEach { $0.close() }
        }
    }

    /// Reacts to a request at once, before the brain has answered.
    func startThinking() {
        if let mouse = CGEvent(source: nil)?.location {
            if model.cursor == nil { model.cursor = CGPoint(x: mouse.x + Self.startOffset, y: mouse.y + Self.startOffset) }
            placeAnswer(near: mouse)
        }
        model.words = ""
    }

    /// Writes the answer under the badge.
    func write(_ words: String, isFinished: Bool) {
        if model.wordsPosition == .zero, let mouse = CGEvent(source: nil)?.location { placeAnswer(near: mouse) }
        model.words = words
        model.isWriting = !isFinished
    }

    private func placeAnswer(near mouse: CGPoint) {
        guard let screen = NSScreen.screens.first(where: { Self.globalBounds(of: $0).contains(mouse) }) else { return }
        let bounds = Self.globalBounds(of: screen)
        let menuBar = screen.frame.maxY - screen.visibleFrame.maxY
        model.wordsPosition = CGPoint(x: bounds.midX, y: bounds.minY + menuBar + Self.answerTop)
    }

    func moveCursor(to point: CGPoint) async {
        guard model.cursor != point else { return }
        if let start = model.cursor {
            // Long moves lean the most.
            model.lean = max(-1, min(1, (point.x - start.x) / Self.fullLeanDistance)) * Self.maxLean
            model.moves += 1
        }
        model.cursor = point
        try? await Task.sleep(for: glide)
    }

    func showClick() { model.clicks += 1 }

    /// The canvas stays, because the user may still be looking at it.
    func hideCursor() {
        model.cursor = nil
        model.words = ""
    }

    private func buildPanels() {
        panels.forEach { $0.close() }
        panels = NSScreen.screens.flatMap { screen in
            let bounds = Self.globalBounds(of: screen)
            let drawings = Self.panel(on: screen, showing: CanvasView(canvas: canvas, bounds: bounds))
            drawings.title = Self.canvasTitle
            return [drawings, Self.panel(on: screen, showing: OverlayView(model: model, bounds: bounds, glide: glide))]
        }
    }

    private static func panel(on screen: NSScreen, showing view: some View) -> NSPanel {
        let panel = NSPanel(contentRect: screen.frame, styleMask: [.borderless, .nonactivatingPanel],
                                backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        panel.isReleasedWhenClosed = false
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        panel.contentView = NSHostingView(rootView: view)
        panel.setFrame(screen.frame, display: true)
        panel.orderFrontRegardless()
        return panel
    }

    /// AppKit measures from the bottom of the first screen, the overlay and CGEvent from its top.
    private static func globalBounds(of screen: NSScreen) -> CGRect {
        let frame = screen.frame
        return CGRect(x: frame.minX, y: NSScreen.screens[0].frame.maxY - frame.maxY,
                      width: frame.width, height: frame.height)
    }
}

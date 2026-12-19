import AppKit
import SwiftUI

/// A small panel on top of System Settings with Cuvant's icon, to drag into the list that is open there.
@MainActor
final class PermissionHelper {
    private static let size = CGSize(width: 400, height: 76)
    private static let settingsID = "com.apple.systempreferences"
    private static let sidebarWidth: CGFloat = 220
    private static let bottomMargin: CGFloat = 18

    private(set) var permission: Permission?
    private let panel: NSPanel
    private var follow: Task<Void, Never>?

    init() {
        panel = NSPanel(contentRect: CGRect(origin: .zero, size: Self.size), styleMask: [.borderless, .nonactivatingPanel],
                        backing: .buffered, defer: true)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.level = .floating
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.contentView = NSHostingView(rootView: PermissionHelperView())
    }

    func show(for permission: Permission) {
        close()
        self.permission = permission
        follow = Task {
            var last: CGRect?
            while !Task.isCancelled {
                let frame = Self.settingsFrame()
                // Waits until the window has stopped moving into place.
                if let frame, frame == last { place(on: frame) } else if frame == nil { panel.orderOut(nil) }
                last = frame
                try? await Task.sleep(for: .milliseconds(100))
            }
        }
    }

    func close() {
        follow?.cancel()
        permission = nil
        panel.orderOut(nil)
    }

    private func place(on settings: CGRect) {
        let list = (settings.minX + Self.sidebarWidth)...settings.maxX
        let x: CGFloat = (list.lowerBound + list.upperBound - Self.size.width) / 2
        panel.setFrameOrigin(CGPoint(x: x, y: settings.minY + Self.bottomMargin))
        if !panel.isVisible { panel.orderFrontRegardless() }
    }

    /// Where the System Settings window is, while it is the app in front.
    private static func settingsFrame() -> CGRect? {
        guard let app = NSWorkspace.shared.frontmostApplication, app.bundleIdentifier == settingsID,
              let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
                as? [[CFString: Any]] else { return nil }
        for window in windows where window[kCGWindowOwnerPID] as? pid_t == app.processIdentifier
            && window[kCGWindowLayer] as? Int == 0 {
            guard let bounds = window[kCGWindowBounds] as? NSDictionary, let frame = CGRect(dictionaryRepresentation: bounds),
                  frame.width > size.width + sidebarWidth else { continue }
            // Window lists measure from the top of the first screen, AppKit from its bottom.
            return CGRect(x: frame.minX, y: NSScreen.screens[0].frame.height - frame.maxY, width: frame.width, height: frame.height)
        }
        return nil
    }
}

private struct PermissionHelperView: View {
    @State private var isDragging = false

    var body: some View {
        HStack(spacing: 12) {
            Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 48, height: 48).opacity(isDragging ? 0 : 1)
            VStack(alignment: .leading, spacing: 2) {
                Text("Drag Cuvant into the list").font(.system(size: 14, weight: .semibold))
                Text("This closes by itself once it's allowed").font(.system(size: 12)).foregroundStyle(.secondary)
            }
            Spacer()
            Image(systemName: "arrow.up").font(.system(size: 17, weight: .semibold)).foregroundStyle(Color.cuvantBlue)
                .phaseAnimator([0.0, -5.0]) { $0.offset(y: $1) } animation: { _ in .easeInOut(duration: 0.75) }
        }
        .padding(.horizontal, 16)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.regularMaterial, in: .rect(cornerRadius: 20))
        .overlay(RoundedRectangle(cornerRadius: 20).strokeBorder(.primary.opacity(0.1), lineWidth: 0.5))
        .overlay(AppDragSource(isDragging: $isDragging))
    }
}

/// Drags the app itself, the way the Finder does, because that is what System Settings accepts.
private struct AppDragSource: NSViewRepresentable {
    @Binding var isDragging: Bool

    func makeNSView(context: Context) -> DragView { DragView() }
    func updateNSView(_ view: DragView, context: Context) { view.onDrag = { isDragging = $0 } }

    final class DragView: NSView, NSDraggingSource {
        private static let iconSize = 48.0

        var onDrag: (Bool) -> Void = { _ in }

        // System Settings stays the active app, so the first click must already count.
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
        override func mouseDown(with event: NSEvent) {}
        override func resetCursorRects() { addCursorRect(bounds, cursor: .openHand) }

        override func mouseDragged(with event: NSEvent) {
            let item = NSDraggingItem(pasteboardWriter: Bundle.main.bundleURL as NSURL)
            let point = convert(event.locationInWindow, from: nil)
            item.setDraggingFrame(CGRect(x: point.x - Self.iconSize / 2, y: point.y - Self.iconSize / 2,
                                         width: Self.iconSize, height: Self.iconSize),
                                  contents: NSApp.applicationIconImage)
            beginDraggingSession(with: [item], event: event, source: self)
            onDrag(true)
        }

        func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation {
            context == .outsideApplication ? [.copy, .link, .generic] : []
        }

        func draggingSession(_ session: NSDraggingSession, endedAt point: NSPoint, operation: NSDragOperation) { onDrag(false) }
    }
}

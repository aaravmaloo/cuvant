import CoreGraphics
import Foundation

/// Which window is on top at each point of the desktop, without OpenDive's own windows.
struct WindowMap {
    struct Window: Equatable {
        let id: Int
        let owner: pid_t
        let bounds: CGRect
    }

    private let windows: [Window]

    static func current() -> WindowMap {
        let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
        return WindowMap(windows: (list as? [[String: Any]] ?? []).compactMap { info in
            guard let owner = info[kCGWindowOwnerPID as String] as? pid_t, owner != getpid(),
                  let id = info[kCGWindowNumber as String] as? Int,
                  let values = info[kCGWindowBounds as String] as? NSDictionary,
                  let bounds = CGRect(dictionaryRepresentation: values) else { return nil }
            return Window(id: id, owner: owner, bounds: bounds)
        })
    }

    init(windows: [Window]) { self.windows = windows }

    func window(at point: CGPoint) -> Window? { windows.first { $0.bounds.contains(point) } }
}

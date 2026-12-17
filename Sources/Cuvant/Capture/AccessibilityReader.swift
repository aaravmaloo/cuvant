import AppKit
import ApplicationServices

struct ScreenElement {
    let role: String
    let label: String
    let frame: CGRect
}

/// Reads macOS Accessibility data. Frames are in global points with a top-left origin, like CGEvent.
struct AccessibilityReader {
    private static let messagingTimeout: Float = 0.5
    private static let searchSeconds = 1.0
    /// Browsers have their web page well within this many elements.
    private static let pageSearchLimit = 600
    private static let interactiveRoles: Set<String> = [
        "AXButton", "AXLink", "AXTextField", "AXTextArea", "AXSearchField", "AXCheckBox", "AXRadioButton",
        "AXPopUpButton", "AXComboBox", "AXMenuButton", "AXMenuItem", "AXSlider", "AXDisclosureTriangle",
        "AXRow", "AXCell", "AXImage",
    ]

    let maxElements: Int

    /// Labelled interactive elements in the app's focused window, breadth first.
    func elements(in app: NSRunningApplication) -> [ScreenElement] {
        let appElement = AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetMessagingTimeout(appElement, Self.messagingTimeout)
        // Electron apps build their accessibility tree only after this is set.
        AXUIElementSetAttributeValue(appElement, "AXManualAccessibility" as CFString, kCFBooleanTrue)
        guard let window = Self.frontWindow(of: appElement) else { return [] }

        let deadline = Date().addingTimeInterval(Self.searchSeconds)
        var found: [ScreenElement] = []
        var queue = [window]
        var next = 0
        while next < queue.count, found.count < maxElements, Date() < deadline {
            let element = queue[next]
            next += 1
            if let role = element.string(kAXRoleAttribute), Self.interactiveRoles.contains(role),
               let frame = element.frame, frame.width > 1, frame.height > 1,
               Self.isOnScreen(CGPoint(x: frame.midX, y: frame.midY)) {
                let label = element.label
                if !label.isEmpty { found.append(ScreenElement(role: role, label: label, frame: frame)) }
            }
            queue += element.elements(kAXChildrenAttribute)
        }
        return found
    }

    func frontWindow(of app: NSRunningApplication) -> (title: String, frame: CGRect?)? {
        let appElement = AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetMessagingTimeout(appElement, Self.messagingTimeout)
        return Self.frontWindow(of: appElement).map { ($0.string(kAXTitleAttribute) ?? "", $0.frame) }
    }

    private static func frontWindow(of app: AXUIElement) -> AXUIElement? {
        // System prompts have windows but never report a focused one.
        app.element(kAXFocusedWindowAttribute) ?? app.elements(kAXWindowsAttribute).first
    }

    /// The address of the web page in the app's front window, if it is still loading.
    func loadingPage(in app: NSRunningApplication) -> URL? {
        let appElement = AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetMessagingTimeout(appElement, Self.messagingTimeout)
        guard let window = Self.frontWindow(of: appElement) else { return nil }
        var queue = [window]
        var next = 0
        while next < min(queue.count, Self.pageSearchLimit) {
            let element = queue[next]
            next += 1
            // Some browsers draw their own buttons as a web page too, but not from a web address.
            if element.string(kAXRoleAttribute) == "AXWebArea", let url = element.url, url.scheme?.hasPrefix("http") == true {
                return element.bool("AXLoaded") == false ? url : nil
            }
            queue += element.elements(kAXChildrenAttribute)
        }
        return nil
    }

    private static func isOnScreen(_ point: CGPoint) -> Bool {
        var count: UInt32 = 0
        CGGetDisplaysWithPoint(point, 0, nil, &count)
        return count > 0
    }

    /// The element at a point, looking through Cuvant's own windows because the brain cannot see them.
    func element(at point: CGPoint) -> AXUIElement? {
        let topmost = Self.element(at: point, in: AXUIElementCreateSystemWide())
        guard topmost?.processID == getpid() else { return topmost }
        return WindowMap.current().window(at: point).flatMap {
            Self.element(at: point, in: AXUIElementCreateApplication($0.owner))
        }
    }

    private static func element(at point: CGPoint, in scope: AXUIElement) -> AXUIElement? {
        AXUIElementSetMessagingTimeout(scope, messagingTimeout)
        var element: AXUIElement?
        AXUIElementCopyElementAtPosition(scope, Float(point.x), Float(point.y), &element)
        return element
    }

    /// The window at a point, if it belongs to an app rather than the Dock or the menu bar.
    func window(at point: CGPoint) -> AXUIElement? { element(at: point)?.element(kAXWindowAttribute) }

    func focusedWindow() -> AXUIElement? {
        NSWorkspace.shared.frontmostApplication.flatMap {
            AXUIElementCreateApplication($0.processIdentifier).element(kAXFocusedWindowAttribute)
        }
    }

    func focusedElement() -> AXUIElement? {
        let system = AXUIElementCreateSystemWide()
        AXUIElementSetMessagingTimeout(system, Self.messagingTimeout)
        return system.element(kAXFocusedUIElementAttribute)
    }
}

extension AXUIElement {
    private static let maxLabelLength = 80
    private static let labelSearchDepth = 3

    private func attribute(_ name: String) -> CFTypeRef? {
        var value: CFTypeRef?
        AXUIElementCopyAttributeValue(self, name as CFString, &value)
        return value
    }

    func string(_ name: String) -> String? { attribute(name) as? String }

    func bool(_ name: String) -> Bool? { attribute(name) as? Bool }

    var url: URL? { attribute(kAXURLAttribute) as? URL }

    func element(_ name: String) -> AXUIElement? {
        guard let value = attribute(name), CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
        return (value as! AXUIElement)
    }

    func elements(_ name: String) -> [AXUIElement] { attribute(name) as? [AXUIElement] ?? [] }

    var isSecureTextField: Bool { string(kAXSubroleAttribute) == kAXSecureTextFieldSubrole }

    var processID: pid_t {
        var pid: pid_t = 0
        AXUIElementGetPid(self, &pid)
        return pid
    }

    var label: String {
        let names = [kAXTitleAttribute, kAXDescriptionAttribute, kAXPlaceholderValueAttribute, kAXHelpAttribute]
            + (isSecureTextField ? [] : [kAXValueAttribute])
        let text = names.lazy.compactMap { self.string($0) }.first { !$0.isEmpty } ?? ""
        return String(text.replacingOccurrences(of: "\n", with: " ").prefix(Self.maxLabelLength))
    }

    /// An icon inside a button often has no label of its own, so look at its closest ancestors too.
    var nearestLabel: String {
        var element: AXUIElement? = self
        for _ in 0..<Self.labelSearchDepth {
            guard let current = element else { break }
            if !current.label.isEmpty { return current.label }
            element = current.element(kAXParentAttribute)
        }
        return ""
    }

    var frame: CGRect? {
        guard let position = attribute(kAXPositionAttribute), CFGetTypeID(position) == AXValueGetTypeID(),
              let size = attribute(kAXSizeAttribute), CFGetTypeID(size) == AXValueGetTypeID() else { return nil }
        var frame = CGRect.zero
        AXValueGetValue(position as! AXValue, .cgPoint, &frame.origin)
        AXValueGetValue(size as! AXValue, .cgSize, &frame.size)
        return frame
    }
}

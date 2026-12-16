import ApplicationServices
import Carbon.HIToolbox

/// Presses controls through Accessibility, so the user's pointer stays where it is.
struct ElementPresser {
    private static let searchDepth = 3
    private static let textFieldRoles: Set<String> = ["AXTextField", "AXSearchField", "AXComboBox"]
    private static let keyboardRoles: Set<String> = ["AXButton", "AXLink"]
    private static let focusAttempts = 20
    private static let focusPause = Duration.milliseconds(5)

    let accessibility: AccessibilityReader

    /// Returns false when only a real click will do.
    func press(at point: CGPoint) async throws -> Bool {
        var candidate = accessibility.element(at: point)
        for _ in 0..<Self.searchDepth {
            guard let element = candidate else { return false }
            let role = element.string(kAXRoleAttribute) ?? ""
            // In a field that already has focus, a click places the insertion point. That needs the mouse.
            if Self.textFieldRoles.contains(role) {
                guard !element.isFocusedInApp else { return false }
                return try await focus(element)
            }
            if element.actionNames.contains(kAXPressAction) {
                // Pressing a menu button does not return until its menu closes, which counts as a timeout.
                return [.success, .cannotComplete].contains(AXUIElementPerformAction(element, kAXPressAction as CFString))
            }
            // Vivaldi's web content answers AXPress with success but ignores it. Focus and Return do work there.
            if Self.keyboardRoles.contains(role) {
                guard try await focus(element) else { return false }
                pressReturn(in: element.processID)
                return true
            }
            candidate = element.element(kAXParentAttribute)
        }
        return false
    }

    /// True only once the app itself reports the focus. Otherwise a key press could land in another window.
    private func focus(_ element: AXUIElement) async throws -> Bool {
        guard AXUIElementSetAttributeValue(element, kAXFocusedAttribute as CFString, kCFBooleanTrue) == .success else {
            return false
        }
        for _ in 0..<Self.focusAttempts {
            if element.isFocusedInApp { return true }
            try await Task.sleep(for: Self.focusPause)
        }
        return false
    }

    private func pressReturn(in process: pid_t) {
        for isDown in [true, false] {
            let event = CGEvent(keyboardEventSource: nil, virtualKey: CGKeyCode(kVK_Return), keyDown: isDown)
            event?.flags = []
            event?.postToPid(process)
        }
    }
}

private extension AXUIElement {
    var actionNames: [String] {
        var names: CFArray?
        AXUIElementCopyActionNames(self, &names)
        return names as? [String] ?? []
    }

    var isFocusedInApp: Bool {
        AXUIElementCreateApplication(processID).element(kAXFocusedUIElementAttribute).map { CFEqual($0, self) } ?? false
    }
}

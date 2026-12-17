import AppKit

/// Performs actions with synthetic input events. Runs off the main thread so double Escape stays responsive.
actor ActionExecutor {
    /// Marks our own events, so `UserInputMonitor` reacts only to the physical mouse and keyboard.
    static let eventTag: Int64 = 0x4455_4F53

    private static let keyDelay = Duration.milliseconds(5)
    private static let pointerDelay = Duration.milliseconds(30)
    private static let dragSteps = 12
    private static let samePlace = 8.0
    private static let launchWait = Duration.seconds(2)

    private let accessibility: AccessibilityReader
    private let presser: ElementPresser
    private let catalog: AppCatalog
    private let waitForQuietMouse: @Sendable () async throws -> Void
    private var lastPress: CGPoint?
    private var clickedWindow: AXUIElement?
    private var elements: [ScreenElement] = []
    private let source: CGEventSource? = {
        let source = CGEventSource(stateID: .privateState)
        source?.userData = ActionExecutor.eventTag
        return source
    }()

    /// `waitForQuietMouse` runs before the user's pointer is borrowed.
    init(config: AppConfig, catalog: AppCatalog, waitForQuietMouse: @escaping @Sendable () async throws -> Void = {}) {
        accessibility = AccessibilityReader(maxElements: config.maxAccessibilityElements)
        presser = ElementPresser(accessibility: accessibility)
        self.catalog = catalog
        self.waitForQuietMouse = waitForQuietMouse
    }

    /// What the user is working in, and the middle of that window.
    func situation() -> (description: String, windowCenter: CGPoint?) {
        guard let app = NSWorkspace.shared.frontmostApplication else { return ("No app is in front.", nil) }
        let window = accessibility.frontWindow(of: app)
        var parts = ["App in front: \(app.localizedName ?? "unknown")"]
        if let title = window?.title, !title.isEmpty { parts.append("window: \(title)") }
        if let focused = accessibility.focusedElement(), let role = focused.string(kAXRoleAttribute) {
            parts.append("keyboard focus: \(role.dropFirst(2)) \(focused.label)")
        }
        return (parts.joined(separator: ", "), window?.frame.map { CGPoint(x: $0.midX, y: $0.midY) })
    }

    /// The web page the user is looking at, if it is still loading.
    func loadingPage() -> URL? {
        guard let app = NSWorkspace.shared.frontmostApplication, AppCatalog.isBrowser(app) else { return nil }
        return accessibility.loadingPage(in: app)
    }

    func target(of action: DesktopAction) throws -> ActionTarget {
        var target = ActionTarget()
        let frontApp = NSWorkspace.shared.frontmostApplication
        target.appName = frontApp?.localizedName ?? ""
        target.appBundleID = frontApp?.bundleIdentifier ?? ""
        switch action {
        case .click(let point, _, _, _, _), .drag(_, let point, _):
            describe(accessibility.element(at: point), in: &target)
        case .clickElement(let id, _):
            let element = try element(id)
            describe(accessibility.element(at: element.center), in: &target)
            target.label = element.label
        case .typeText, .pressKeys:
            target.isSecureField = accessibility.focusedElement()?.isSecureTextField ?? false
            target.isDuosor = frontApp?.processIdentifier == getpid()
        case .listElements, .move, .scroll, .openApp, .openURL, .wait:
            break
        }
        return target
    }

    /// Where the action happens on the desktop, if it has a place.
    func point(of action: DesktopAction) throws -> CGPoint? {
        if case .clickElement(let id, _) = action { return try element(id).center }
        return action.point
    }

    /// Returns a short result for the model.
    func perform(_ action: DesktopAction) async throws -> String {
        switch action {
        case .click(let point, let rightButton, let count, let modifiers, _):
            guard !rightButton, count == 1, modifiers.isEmpty else {
                clickedWindow = accessibility.window(at: point)
                try await borrowMouse(over: clickedWindow) {
                    try await self.mouseClick(point, rightButton: rightButton, count: count, modifiers: modifiers)
                }
                break
            }
            try await click(point)
        case .clickElement(let id, _):
            try await click(element(id).center)
        case .listElements:
            return listElements()
        case .move(let point):
            // Hovering only works while the pointer stays there.
            try await waitForQuietMouse()
            postMouse(.mouseMoved, at: point, button: .left)
        case .drag(let start, let end, _):
            clickedWindow = accessibility.window(at: start)
            try await borrowMouse(over: clickedWindow) { try await self.drag(from: start, to: end) }
        case .typeText(let text):
            try await type(text)
        case .pressKeys(let combo, _):
            try await press(combo.keyCode, flags: combo.flags)
        case .scroll(let point, let direction, let lines):
            try await borrowMouse { try await self.scroll(at: point, direction, lines: Int32(lines)) }
        case .openApp(let name):
            clickedWindow = nil
            try await waitUntilInFront(
                NSWorkspace.shared.openApplication(at: catalog.find(name), configuration: .init()))
        case .openURL(let url):
            clickedWindow = nil
            try await waitUntilInFront(NSWorkspace.shared.open(url, configuration: .init()))
        case .wait(let seconds):
            try await Task.sleep(for: .seconds(seconds))
        }
        // Input can be ignored by the app, so only the screenshot shows whether it worked.
        return "sent"
    }

    /// Presses leave the user's app in front, but keys go to the front app. So the clicked window comes forward first.
    func prepareKeyboard(for action: DesktopAction) async throws {
        guard action.usesKeyboard, let window = clickedWindow else { return }
        clickedWindow = nil
        try await bringToFront(window)
    }

    /// Many apps ignore the click that brings their window forward, so this happens before one.
    private func bringToFront(_ window: AXUIElement) async throws {
        guard let app = NSRunningApplication(processIdentifier: window.processID), app.activationPolicy == .regular,
              accessibility.focusedWindow() != window else { return }
        AXUIElementPerformAction(window, kAXRaiseAction as CFString)
        AXUIElementSetAttributeValue(AXUIElementCreateApplication(window.processID),
                                     kAXFrontmostAttribute as CFString, kCFBooleanTrue)
        try await waitUntilInFront(app)
    }

    private func describe(_ element: AXUIElement?, in target: inout ActionTarget) {
        guard let element else { return }
        target.label = element.nearestLabel
        target.isDuosor = element.processID == getpid()
    }

    private func element(_ id: Int) throws -> ScreenElement {
        guard elements.indices.contains(id) else {
            throw DuosorError("No element \(id). Call list_elements again.")
        }
        return elements[id]
    }

    private func listElements() -> String {
        elements = NSWorkspace.shared.frontmostApplication.map(accessibility.elements) ?? []
        guard !elements.isEmpty else { return "This window exposes no labelled controls. Use click with coordinates." }
        return elements.enumerated()
            .map { "\($0.offset) \($0.element.role.dropFirst(2)) \"\($0.element.label)\"" }
            .joined(separator: "\n")
    }

    /// Leaves the user's pointer alone if it can. A repeated click means that did not work, so it uses the pointer.
    private func click(_ point: CGPoint) async throws {
        clickedWindow = accessibility.window(at: point)
        let isRepeat = lastPress.map { hypot($0.x - point.x, $0.y - point.y) < Self.samePlace } ?? false
        if !isRepeat, try await presser.press(at: point) {
            lastPress = point
        } else {
            lastPress = nil
            try await borrowMouse(over: clickedWindow) { try await self.mouseClick(point) }
        }
    }

    /// Uses the user's pointer once they leave it alone, then puts it back.
    private func borrowMouse(over window: AXUIElement? = nil, _ body: () async throws -> Void) async throws {
        try await waitForQuietMouse()
        if let window { try await bringToFront(window) }
        let original = CGEvent(source: nil)?.location
        try await body()
        try await Task.sleep(for: Self.pointerDelay)
        guard let original else { return }
        CGWarpMouseCursorPosition(original)
        // Without this the pointer ignores the user's hand for a quarter of a second.
        CGAssociateMouseAndMouseCursorPosition(1)
    }

    /// Typing right after opening an app must not reach the previous one.
    private func waitUntilInFront(_ app: NSRunningApplication) async throws {
        let deadline = ContinuousClock.now + Self.launchWait
        while NSWorkspace.shared.frontmostApplication?.processIdentifier != app.processIdentifier,
              ContinuousClock.now < deadline {
            try await Task.sleep(for: Self.pointerDelay)
        }
    }

    private func mouseClick(
        _ point: CGPoint, rightButton: Bool = false, count: Int = 1, modifiers: CGEventFlags = []
    ) async throws {
        let button: CGMouseButton = rightButton ? .right : .left
        postMouse(.mouseMoved, at: point, button: button)
        try await Task.sleep(for: Self.pointerDelay)
        for click in 1...count {
            postMouse(rightButton ? .rightMouseDown : .leftMouseDown, at: point, button: button, clickState: click, flags: modifiers)
            postMouse(rightButton ? .rightMouseUp : .leftMouseUp, at: point, button: button, clickState: click, flags: modifiers)
        }
    }

    private func drag(from start: CGPoint, to end: CGPoint) async throws {
        postMouse(.mouseMoved, at: start, button: .left)
        try await Task.sleep(for: Self.pointerDelay)
        postMouse(.leftMouseDown, at: start, button: .left)
        // Never leave the button held down, even when the user stops the drag halfway.
        var position = start
        defer { postMouse(.leftMouseUp, at: position, button: .left) }
        for step in 1...Self.dragSteps {
            try await Task.sleep(for: Self.pointerDelay)
            let progress = Double(step) / Double(Self.dragSteps)
            position = CGPoint(x: start.x + (end.x - start.x) * progress, y: start.y + (end.y - start.y) * progress)
            postMouse(.leftMouseDragged, at: position, button: .left)
        }
    }

    private func postMouse(
        _ type: CGEventType, at point: CGPoint, button: CGMouseButton, clickState: Int = 1, flags: CGEventFlags = []
    ) {
        let event = CGEvent(mouseEventSource: source, mouseType: type, mouseCursorPosition: point, mouseButton: button)
        event?.setIntegerValueField(.mouseEventClickState, value: Int64(clickState))
        event?.flags = flags
        event?.post(tap: .cghidEventTap)
    }

    /// One key press per character, because apps such as Calculator read only the first character of an event.
    private func type(_ text: String) async throws {
        for character in text {
            if character.isNewline {
                try await press(KeyCombo("return").keyCode, flags: [])
            } else {
                let key = KeyCombo.key(for: character)
                try await press(key?.code ?? 0, flags: key?.flags ?? [], character: character)
            }
        }
    }

    /// `character` overrides what the key would type, so typing does not depend on the keyboard layout.
    private func press(_ key: CGKeyCode, flags: CGEventFlags, character: Character? = nil) async throws {
        for isDown in [true, false] {
            let event = CGEvent(keyboardEventSource: source, virtualKey: key, keyDown: isDown)
            event?.flags = flags
            if let character {
                let units = Array(String(character).utf16)
                event?.keyboardSetUnicodeString(stringLength: units.count, unicodeString: units)
            }
            event?.post(tap: .cghidEventTap)
        }
        try await Task.sleep(for: Self.keyDelay)
    }

    private func scroll(at point: CGPoint, _ direction: DesktopAction.Direction, lines: Int32) async throws {
        postMouse(.mouseMoved, at: point, button: .left)
        try await Task.sleep(for: Self.pointerDelay)
        let (vertical, horizontal): (Int32, Int32) = switch direction {
        case .up: (lines, 0)
        case .down: (-lines, 0)
        case .left: (0, lines)
        case .right: (0, -lines)
        }
        CGEvent(scrollWheelEvent2Source: source, units: .line, wheelCount: 2,
                wheel1: vertical, wheel2: horizontal, wheel3: 0)?.post(tap: .cghidEventTap)
    }
}

private extension ScreenElement {
    var center: CGPoint { CGPoint(x: frame.midX, y: frame.midY) }
}

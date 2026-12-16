import AppKit
import Carbon.HIToolbox

struct DoubleTapDetector {
    let interval: TimeInterval
    private var lastTap: TimeInterval?

    init(interval: TimeInterval) { self.interval = interval }

    mutating func tap(at time: TimeInterval) -> Bool {
        defer { lastTap = time }
        guard let lastTap else { return false }
        return time - lastTap <= interval
    }
}

/// Watches the physical keyboard and mouse. Double Escape stops everything. The agent borrows the pointer only
/// while the user leaves it alone, and looks again if a click of theirs changed what it was about to use.
@MainActor
final class UserInputMonitor {
    private static let pollInterval = Duration.milliseconds(100)
    private static let smallestMove = 2.0

    private let quietTime: TimeInterval
    private let onDoubleEscape: () -> Void
    private var escape: DoubleTapDetector
    private var tap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?
    private var lastMove: TimeInterval = 0
    /// Where the user clicked since the last `forgetClicks`.
    private(set) var clicks: [CGPoint] = []

    init(config: AppConfig, onDoubleEscape: @escaping () -> Void) {
        quietTime = Double(config.mouseQuietMilliseconds) / 1000
        escape = DoubleTapDetector(interval: config.doubleEscapeSeconds)
        self.onDoubleEscape = onDoubleEscape
    }

    func start() throws {
        let types: [CGEventType] = [.keyDown, .mouseMoved, .leftMouseDragged, .leftMouseDown, .rightMouseDown]
        let mask = types.reduce(CGEventMask(0)) { $0 | 1 << $1.rawValue }
        let callback: CGEventTapCallBack = { _, type, event, context in
            // The tap is attached to the main run loop, so this is the main thread.
            MainActor.assumeIsolated {
                Unmanaged<UserInputMonitor>.fromOpaque(context!).takeUnretainedValue().handle(type, event)
            }
            return Unmanaged.passUnretained(event)
        }
        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap, place: .headInsertEventTap, options: .listenOnly, eventsOfInterest: mask,
            callback: callback, userInfo: Unmanaged.passUnretained(self).toOpaque()) else {
            throw OpenDiveError("The stop shortcut could not start. Allow OpenDive under Accessibility.")
        }
        self.tap = tap
        runLoopSource = CFMachPortCreateRunLoopSource(nil, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), runLoopSource, .commonModes)
    }

    func stop() {
        guard let tap else { return }
        CFRunLoopRemoveSource(CFRunLoopGetMain(), runLoopSource, .commonModes)
        CFMachPortInvalidate(tap)
        self.tap = nil
    }

    func forgetClicks(after count: Int = 0) { clicks = Array(clicks.prefix(count)) }

    /// Returns once the user has left the mouse alone for a moment.
    func waitForQuietMouse() async throws {
        while ProcessInfo.processInfo.systemUptime - lastMove < quietTime {
            try await Task.sleep(for: Self.pollInterval)
        }
    }

    private func handle(_ type: CGEventType, _ event: CGEvent) {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
            return
        }
        guard event.getIntegerValueField(.eventSourceUserData) != ActionExecutor.eventTag else { return }
        let now = ProcessInfo.processInfo.systemUptime
        switch type {
        case .keyDown:
            let isEscape = event.getIntegerValueField(.keyboardEventKeycode) == Int64(kVK_Escape)
            let isRepeat = event.getIntegerValueField(.keyboardEventAutorepeat) != 0
            if isEscape, !isRepeat, escape.tap(at: now) { onDoubleEscape() }
        case .leftMouseDown, .rightMouseDown:
            clicks.append(event.location)
            lastMove = now
        default:
            let distance = hypot(event.getDoubleValueField(.mouseEventDeltaX), event.getDoubleValueField(.mouseEventDeltaY))
            if distance >= Self.smallestMove { lastMove = now }
        }
    }
}

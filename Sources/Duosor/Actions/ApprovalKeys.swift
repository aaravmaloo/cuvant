import AppKit
import Carbon.HIToolbox

/// While a question is open, Tab and Escape on the physical keyboard answer it instead of reaching the app in front.
@MainActor
final class ApprovalKeys {
    enum Event { case tabDown, tabUp, escape }

    private let onEvent: (Event) -> Void
    private var tap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?

    init(onEvent: @escaping (Event) -> Void) { self.onEvent = onEvent }

    func start() {
        let mask = CGEventMask(1 << CGEventType.keyDown.rawValue | 1 << CGEventType.keyUp.rawValue)
        let callback: CGEventTapCallBack = { _, type, event, context in
            // The tap is attached to the main run loop, so this is the main thread.
            let isTaken = MainActor.assumeIsolated {
                Unmanaged<ApprovalKeys>.fromOpaque(context!).takeUnretainedValue().takes(type, event)
            }
            return isTaken ? nil : Unmanaged.passUnretained(event)
        }
        // Placed behind the monitor that watches for a double Escape, so that keeps working.
        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap, place: .tailAppendEventTap, options: .defaultTap, eventsOfInterest: mask,
            callback: callback, userInfo: Unmanaged.passUnretained(self).toOpaque()) else { return }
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

    private func takes(_ type: CGEventType, _ event: CGEvent) -> Bool {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
            return false
        }
        // The brain must not be able to answer for the user, and cmd+tab still switches apps.
        guard event.getIntegerValueField(.eventSourceUserData) != ActionExecutor.eventTag,
              event.flags.isDisjoint(with: [.maskCommand, .maskControl, .maskAlternate, .maskShift]) else { return false }
        let isRepeat = event.getIntegerValueField(.keyboardEventAutorepeat) != 0
        switch (Int(event.getIntegerValueField(.keyboardEventKeycode)), type) {
        case (kVK_Tab, .keyDown): if !isRepeat { onEvent(.tabDown) }
        case (kVK_Tab, .keyUp): onEvent(.tabUp)
        case (kVK_Escape, .keyDown): if !isRepeat { onEvent(.escape) }
        case (kVK_Escape, .keyUp): break
        default: return false
        }
        return true
    }
}

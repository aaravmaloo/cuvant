import Carbon.HIToolbox

/// A shortcut that works in every app.
@MainActor
final class HotKey {
    private let action: () -> Void
    private var handler: EventHandlerRef?
    private var hotKey: EventHotKeyRef?

    init(_ combo: KeyCombo, action: @escaping () -> Void) {
        self.action = action
        var type = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, _, context in
            // Carbon calls handlers on the main thread.
            MainActor.assumeIsolated { Unmanaged<HotKey>.fromOpaque(context!).takeUnretainedValue().action() }
            return noErr
        }, 1, &type, Unmanaged.passUnretained(self).toOpaque(), &handler)
        RegisterEventHotKey(UInt32(combo.keyCode), combo.carbonModifiers, EventHotKeyID(signature: 0x4F44_4956, id: 1),
                            GetApplicationEventTarget(), 0, &hotKey)
    }
}

private extension KeyCombo {
    var carbonModifiers: UInt32 {
        let pairs: [(CGEventFlags, Int)] = [
            (.maskCommand, cmdKey), (.maskControl, controlKey), (.maskAlternate, optionKey), (.maskShift, shiftKey),
        ]
        return pairs.reduce(0) { flags.contains($1.0) ? $0 | UInt32($1.1) : $0 }
    }
}

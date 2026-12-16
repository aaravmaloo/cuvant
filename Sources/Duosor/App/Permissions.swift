import ApplicationServices
import AVFoundation

enum Permissions {
    /// Names of the permissions still missing. Asks macOS to show its prompt for each of them.
    static func requestMissing() async -> [String] {
        var missing: [String] = []
        if await !AVCaptureDevice.requestAccess(for: .audio) { missing.append("Microphone") }
        if !CGPreflightScreenCaptureAccess(), !CGRequestScreenCaptureAccess() { missing.append("Screen Recording") }
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        if !AXIsProcessTrustedWithOptions(options) { missing.append("Accessibility") }
        return missing
    }
}

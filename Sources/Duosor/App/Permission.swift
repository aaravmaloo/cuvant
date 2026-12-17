import ApplicationServices
import AVFoundation

/// What macOS must allow before Duosor can work.
enum Permission: String, CaseIterable, Identifiable {
    // Screen Recording comes last because it may need the app to reopen.
    case microphone, accessibility, screenRecording

    var id: Self { self }

    static var areAllAllowed: Bool { allCases.allSatisfy(\.isAllowed) }

    var isAllowed: Bool {
        switch self {
        case .microphone: AVCaptureDevice.authorizationStatus(for: .audio) == .authorized
        case .accessibility: AXIsProcessTrusted()
        case .screenRecording: CGPreflightScreenCaptureAccess()
        }
    }

    var settingsPage: URL {
        let name = switch self {
        case .microphone: "Microphone"
        case .accessibility: "Accessibility"
        case .screenRecording: "ScreenCapture"
        }
        return URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_\(name)")!
    }

    /// macOS tells a running app about Screen Recording only after it reopens, but a new process hears it at once.
    static let screenRecordingFlag = "--can-record-screen"

    static func isScreenRecordingAllowedAfterReopening() async -> Bool {
        await withCheckedContinuation { continuation in
            let process = Process()
            process.executableURL = Bundle.main.executableURL
            process.arguments = [screenRecordingFlag]
            process.terminationHandler = { continuation.resume(returning: $0.terminationStatus == 0) }
            do { try process.run() } catch { continuation.resume(returning: false) }
        }
    }
}

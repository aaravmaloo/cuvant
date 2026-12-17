import AppKit

if CommandLine.arguments.contains(Permission.screenRecordingFlag) {
    exit(CGPreflightScreenCaptureAccess() ? EXIT_SUCCESS : EXIT_FAILURE)
}

MainActor.assumeIsolated {
    let app = NSApplication.shared
    app.setActivationPolicy(.accessory)
    let delegate = AppDelegate()
    if CommandLine.arguments.contains("--diagnose") {
        Task {
            await Diagnostics.run()
            exit(0)
        }
    } else if let flag = CommandLine.arguments.firstIndex(of: "--ask"), flag + 1 < CommandLine.arguments.count {
        Task {
            await TypedRequest.run(Array(CommandLine.arguments[(flag + 1)...]))
            exit(0)
        }
    } else {
        app.delegate = delegate
    }
    app.run()
}

import AppKit
import AVFoundation
import ServiceManagement

/// Where the user is in the set-up and what each screen still needs.
@MainActor
@Observable
final class OnboardingModel {
    enum KeyState: Equatable { case empty, checking, saved, rejected(String) }

    private(set) var step: OnboardingStep
    private(set) var isGoingBack = false
    var isInFront = true

    let account = ChatGPTAccount()

    private(set) var key = KeyState.empty

    private(set) var allowed: Set<Permission> = []
    /// Screen Recording is on, but macOS tells this app only after it reopens.
    private(set) var needsReopening = false

    var hasPressedShortcut = false
    private(set) var hasHeldTab = false
    let approval: Approval

    var opensAtLogin = true

    @ObservationIgnored var onFinish: () -> Void = {}
    /// Something in the browser or System Settings is done, so the user can come back.
    @ObservationIgnored var onReturn: () -> Void = {}
    @ObservationIgnored private let helper = PermissionHelper()

    init(step: OnboardingStep, config: AppConfig) {
        self.step = step
        approval = Approval(config: config)
        if (try? GeminiKey.saved()) != nil { key = .saved }
        account.onSignIn = { [weak self] in self?.onReturn() }
        if OnboardingStep.Progress.current.hasFinished { opensAtLogin = SMAppService.mainApp.status == .enabled }
    }

    var canContinue: Bool {
        switch step {
        case .welcome, .ready: true
        case .chatGPT: if case .signedIn = account.state { true } else { false }
        case .geminiKey: key == .saved
        case .permissions: needsReopening || allowed.count == Permission.allCases.count
        case .practice: hasHeldTab
        }
    }

    func goOn() {
        if step == .permissions, needsReopening { return reopen() }
        guard let next = OnboardingStep(rawValue: step.rawValue + 1) else { return finish() }
        go(to: next, back: false)
    }

    func goBack() {
        if let previous = OnboardingStep(rawValue: step.rawValue - 1) { go(to: previous, back: true) }
    }

    func stop() {
        account.disconnect()
        approval.refuse()
        helper.close()
    }

    private func go(to step: OnboardingStep, back: Bool) {
        isGoingBack = back
        self.step = step
        stop()
    }

    private func finish() {
        OnboardingStep.Progress.markFinished()
        // macOS can refuse this, for example when a company manages the Mac. Duosor works without it.
        if opensAtLogin { try? SMAppService.mainApp.register() } else { try? SMAppService.mainApp.unregister() }
        onFinish()
    }

    // MARK: Gemini key

    func check(key text: String) async {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        key = .checking
        do {
            guard try await GeminiKey.isValid(text) else { return key = .rejected("Google doesn't know this key. Copy it again.") }
            try GeminiKey.save(text)
            key = .saved
        } catch {
            if !Task.isCancelled { key = .rejected(error.localizedDescription) }
        }
    }

    // MARK: Permissions

    func allow(_ permission: Permission) {
        if permission == .microphone, AVCaptureDevice.authorizationStatus(for: .audio) == .notDetermined {
            Task { await AVCaptureDevice.requestAccess(for: .audio) }
        } else {
            NSWorkspace.shared.open(permission.settingsPage)
            if permission != .microphone { helper.show(for: permission) }
        }
    }

    /// Keeps the rows up to date while the screen is open.
    func watchPermissions() async {
        while !Task.isCancelled {
            let before = allowed.union(needsReopening ? [.screenRecording] : [])
            allowed = Set(Permission.allCases.filter(\.isAllowed))
            if !allowed.contains(.screenRecording) {
                needsReopening = await Permission.isScreenRecordingAllowedAfterReopening()
            }
            let now = allowed.union(needsReopening ? [.screenRecording] : [])
            if let helped = helper.permission, now.subtracting(before).contains(helped) {
                helper.close()
                onReturn()
            }
            try? await Task.sleep(for: .seconds(1))
        }
    }

    private func reopen() {
        let waiter = Process()
        waiter.executableURL = URL(filePath: "/bin/sh")
        waiter.arguments = ["-c", "while kill -0 \(getpid()) 2>/dev/null; do sleep 0.1; done; open \"$0\"", Bundle.main.bundlePath]
        guard (try? waiter.run()) != nil else { return }
        NSApp.terminate(nil)
    }

    // MARK: Practice

    /// Tab belongs to the other apps again as soon as the user leaves this window.
    var isWaitingForTab: Bool { step == .practice && hasPressedShortcut && !hasHeldTab && isInFront }

    /// Asks a made-up question until the user has held Tab for it.
    func practiseHolding() async {
        while !Task.isCancelled, isWaitingForTab {
            hasHeldTab = await approval.ask(ApprovalQuestion(title: "Practise"), severity: .medium)
        }
    }
}

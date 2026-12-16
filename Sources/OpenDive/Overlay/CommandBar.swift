import AppKit
import SwiftUI

/// The pill at the top of the screen: shows what is going on, takes typed requests, mutes and stops.
@MainActor
final class CommandBar {
    struct Actions {
        let submit: (String) -> Void
        let toggleMicrophone: () -> Void
        let stop: () -> Void
    }

    @MainActor
    @Observable
    final class Model {
        var status = ""
        var isWorking = false
        var isMicrophoneOn = false
        var isTyping = false
        var text = ""
    }

    private static let size = CGSize(width: 480, height: 64)
    private static let topMargin = 6.0

    let model = Model()
    private let panel: CommandPanel

    init(actions: Actions) {
        panel = CommandPanel(contentRect: CGRect(origin: .zero, size: Self.size),
                             styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.isReleasedWhenClosed = false
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.contentView = NSHostingView(rootView: CommandBarView(
            model: model, actions: actions, startTyping: { [weak self] in self?.startTyping() },
            stopTyping: { [weak self] in self?.stopTyping() }))
    }

    /// Typing works without taking the user's app out of front.
    func startTyping() {
        place()
        model.isTyping = true
        panel.takesKeyboard = true
        panel.makeKeyAndOrderFront(nil)
    }

    /// Gives the keyboard back to the app the user was in.
    func stopTyping() {
        model.isTyping = false
        model.text = ""
        panel.takesKeyboard = false
        panel.orderOut(nil)
        panel.orderFrontRegardless()
    }

    func close() { panel.close() }

    private func place() {
        let mouse = NSEvent.mouseLocation
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(mouse) }) ?? .main else { return }
        panel.setFrameOrigin(NSPoint(x: screen.frame.midX - Self.size.width / 2,
                                     y: screen.visibleFrame.maxY - Self.size.height - Self.topMargin))
    }
}

private final class CommandPanel: NSPanel {
    var takesKeyboard = false
    override var canBecomeKey: Bool { takesKeyboard }
}

private struct CommandBarView: View {
    let model: CommandBar.Model
    let actions: CommandBar.Actions
    let startTyping: () -> Void
    let stopTyping: () -> Void

    @FocusState private var isFocused: Bool

    var body: some View {
        @Bindable var model = model
        HStack(spacing: 10) {
            Circle().fill(OverlayStyle.accent).frame(width: 10, height: 10)
                .phaseAnimator([1.0, 0.35]) { dot, opacity in
                    dot.opacity(model.isWorking ? opacity : 1)
                } animation: { _ in .easeInOut(duration: 0.6) }
                .accessibilityHidden(true)

            if model.isTyping {
                TextField("Tell OpenDive what to do", text: $model.text)
                    .textFieldStyle(.plain)
                    .focused($isFocused)
                    .onSubmit(submit)
                    .onExitCommand(perform: stopTyping)
                    .onAppear { isFocused = true }
                    .frame(width: 320)
            } else {
                Button(action: startTyping) {
                    Text(model.status).lineLimit(1).truncationMode(.head).frame(maxWidth: 300)
                }
                .help("Type a request")
            }

            Button(action: actions.toggleMicrophone) {
                Image(systemName: model.isMicrophoneOn ? "mic.fill" : "mic.slash")
                    .frame(width: 24, height: 24).contentShape(.rect)
            }
            .help(model.isMicrophoneOn ? "Turn off the microphone" : "Turn on the microphone")
            .accessibilityLabel(model.isMicrophoneOn ? "Turn off the microphone" : "Turn on the microphone")

            Button(action: actions.stop) {
                Image(systemName: "stop.circle.fill").frame(width: 24, height: 24).contentShape(.rect)
            }
            .help("Stop OpenDive")
            .accessibilityLabel("Stop OpenDive")
        }
        .buttonStyle(.plain)
        .font(.system(size: 15, weight: .medium))
        .padding(.leading, 16)
        .padding(.trailing, 10)
        .frame(height: 44)
        .modifier(Glass())
        .animation(.smooth(duration: 0.2), value: model.isTyping)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func submit() {
        let request = model.text.trimmingCharacters(in: .whitespacesAndNewlines)
        stopTyping()
        if !request.isEmpty { actions.submit(request) }
    }
}

private struct Glass: ViewModifier {
    func body(content: Content) -> some View {
        if #available(macOS 26, *) {
            content.glassEffect(.regular, in: .capsule)
        } else {
            content.background(.regularMaterial, in: .capsule)
        }
    }
}

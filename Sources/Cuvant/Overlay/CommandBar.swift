import AppKit
import SwiftUI

/// The badge at the top of the screen: shows what is going on, takes typed requests, mutes and stops.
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
        var isClosing = false
        var text = ""
    }

    private static let size = CGSize(width: 640, height: 130)
    private static let topMargin = 4.0
    private static let closingTime = Duration.milliseconds(250)

    let model = Model()
    private let panel: CommandPanel

    init(canvas: Canvas, approval: Approval, actions: Actions) {
        panel = CommandPanel(contentRect: CGRect(origin: .zero, size: Self.size),
                             styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.isReleasedWhenClosed = false
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.contentView = NSHostingView(rootView: CommandBarView(
            model: model, canvas: canvas, approval: approval, actions: actions,
            startTyping: { [weak self] in self?.startTyping() }, stopTyping: { [weak self] in self?.stopTyping() }))
    }

    func show() {
        place()
        panel.orderFrontRegardless()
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

    /// The keyboard goes back at once, while the badge is still on its way out.
    func close() {
        if model.isTyping { stopTyping() }
        panel.ignoresMouseEvents = true
        model.isClosing = true
        Task {
            try? await Task.sleep(for: Self.closingTime)
            panel.close()
        }
    }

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
    let canvas: Canvas
    let approval: Approval
    let actions: CommandBar.Actions
    let startTyping: () -> Void
    let stopTyping: () -> Void

    /// A capsule while there is one line.
    private static let shape = RoundedRectangle(cornerRadius: 20)

    @AppStorage(Speed.defaultsKey) private var speed = Speed.slow
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hasAppeared = false

    private var isShown: Bool { hasAppeared && !model.isClosing }

    var body: some View {
        pill
            .scaleEffect(isShown || reduceMotion ? 1 : 0.85, anchor: .top)
            .offset(y: isShown || reduceMotion ? 0 : -24)
            .opacity(isShown ? 1 : 0)
            .animation(.spring(duration: 0.35, bounce: 0.3), value: isShown)
            .onAppear { hasAppeared = true }
            .padding(.horizontal, 24)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .animation(.smooth(duration: 0.2), value: model.isTyping)
            .animation(.smooth(duration: 0.2), value: model.status)
            .animation(.smooth(duration: 0.2), value: approval.question)
            .animation(.smooth(duration: 0.2), value: canvas.items.isEmpty)
    }

    private var pill: some View {
        HStack(spacing: 8) {
            CuvantSign(isAwake: model.isWorking, size: 20)
            if let question = approval.question {
                ApprovalPrompt(question: question, approval: approval)
                    .padding(.trailing, 6)
                    .padding(.vertical, 7)
                    .transition(.blurReplace)
            } else {
                controls
                    .padding(.trailing, 7)
                    .frame(height: 32)
                    .transition(.blurReplace)
            }
        }
        .padding(.leading, 12)
        .buttonStyle(PressStyle())
        .font(.system(size: 13, weight: .medium))
        .background(Color(nsColor: .textBackgroundColor).opacity(0.7), in: Self.shape)
        .background(.ultraThinMaterial, in: Self.shape)
        .overlay { Self.shape.strokeBorder(.primary.opacity(0.12), lineWidth: 0.5) }
        .shadow(color: .black.opacity(0.16), radius: 8, y: 3)
    }

    private var controls: some View {
        HStack(spacing: 8) {
            if model.isTyping {
                RequestField(model: model, submit: actions.submit, stopTyping: stopTyping)
            } else {
                Button(action: startTyping) {
                    Text(model.status).lineLimit(1).truncationMode(.head)
                        .modifier(Shimmer(isActive: model.isWorking))
                        .contentShape(.rect)
                }
                .help("Type a request")
            }
            if !canvas.items.isEmpty {
                button("eraser.fill", "Erase the drawings") { withAnimation { canvas.clear() } }
            }
            button(speed.symbol, "\(speed.title): \(speed.explanation). Click for \(speed.other.title.lowercased()).") {
                speed = speed.other
            }
            if model.isTyping || !model.isMicrophoneOn {
                button(model.isMicrophoneOn ? "mic.fill" : "mic.slash.fill",
                       model.isMicrophoneOn ? "Turn off the microphone" : "Turn on the microphone",
                       action: actions.toggleMicrophone)
            }
            Button(action: actions.stop) {
                RoundedRectangle(cornerRadius: 2).fill(Color(nsColor: .textBackgroundColor)).frame(width: 7, height: 7)
                    .frame(width: 18, height: 18).background(.primary, in: .circle)
            }
            .help("Stop Cuvant")
            .accessibilityLabel("Stop Cuvant")
        }
    }

    private func button(_ symbol: String, _ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 11)).contentTransition(.symbolEffect(.replace))
                .frame(width: 18, height: 18).contentShape(.rect)
        }
        .help(title)
        .accessibilityLabel(title)
    }
}

/// Gives way a little while it is pressed.
private struct PressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.88 : 1)
            .animation(.spring(duration: 0.2, bounce: 0.4), value: configuration.isPressed)
    }
}

private struct RequestField: View {
    @Bindable var model: CommandBar.Model
    let submit: (String) -> Void
    let stopTyping: () -> Void

    @FocusState private var isFocused: Bool

    var body: some View {
        TextField("Tell Cuvant what to do", text: $model.text)
            .textFieldStyle(.plain)
            .focused($isFocused)
            .onSubmit {
                let request = model.text.trimmingCharacters(in: .whitespacesAndNewlines)
                stopTyping()
                if !request.isEmpty { submit(request) }
            }
            .onExitCommand(perform: stopTyping)
            .onAppear { isFocused = true }
            .frame(width: 280)
    }
}

/// Darkens the text from left to right again and again while something is going on.
private struct Shimmer: ViewModifier {
    let isActive: Bool

    func body(content: Content) -> some View {
        content.phaseAnimator([-0.4, 1.4]) { text, position in
            text.mask {
                LinearGradient(
                    stops: [.init(color: .black, location: position - 0.4),
                            .init(color: .black.opacity(isActive ? 0.4 : 1), location: position),
                            .init(color: .black, location: position + 0.4)],
                    startPoint: .leading, endPoint: .trailing)
            }
        } animation: { _ in .linear(duration: 1.1) }
    }
}

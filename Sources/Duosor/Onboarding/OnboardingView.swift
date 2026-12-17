import SwiftUI

/// The frame around every set-up screen: colour at the top, the screen itself, and Back, dots and Continue below.
struct OnboardingView: View {
    static let size = CGSize(width: 460, height: 580)

    let model: OnboardingModel

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                screen
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                    .id(model.step)
                    .transition(transition)
            }
            footer
        }
        .frame(width: Self.size.width, height: Self.size.height)
        .background(alignment: .top) { Sky() }
        .background(Color(nsColor: .textBackgroundColor))
        .tint(.duosorBlue)
        .animation(.smooth(duration: 0.35), value: model.step)
    }

    @ViewBuilder private var screen: some View {
        switch model.step {
        case .welcome: WelcomeScreen()
        case .chatGPT: ChatGPTScreen(account: model.account)
        case .geminiKey: GeminiKeyScreen(model: model)
        case .permissions: PermissionsScreen(model: model)
        case .practice: PracticeScreen(model: model)
        case .ready: ReadyScreen(model: model)
        }
    }

    private var transition: AnyTransition {
        guard !reduceMotion else { return .opacity }
        let distance = model.isGoingBack ? -40.0 : 40.0
        return .asymmetric(insertion: .offset(x: distance).combined(with: .opacity),
                           removal: .offset(x: -distance).combined(with: .opacity))
    }

    private var footer: some View {
        HStack {
            Button("Back", action: model.goBack)
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
                .opacity(model.step == .welcome ? 0 : 1)
                .disabled(model.step == .welcome)
                .frame(maxWidth: .infinity, alignment: .leading)
            StepDots(step: model.step)
            Button(continueTitle, action: model.goOn)
                .buttonStyle(.borderedProminent)
                .buttonBorderShape(.capsule)
                .controlSize(.large)
                .keyboardShortcut(.defaultAction)
                .disabled(!model.canContinue)
                .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .padding(.leading, 34)
        .padding(.trailing, 24)
        .frame(height: 76)
    }

    private var continueTitle: String {
        switch model.step {
        case .welcome: "Get Started"
        case .permissions where model.needsReopening: "Reopen Duosor"
        case .ready: "Start"
        default: "Continue"
        }
    }
}

/// One set-up screen: a picture, a title, a sentence and whatever the user does there.
struct OnboardingScreen<Picture: View, Content: View>: View {
    let title: String
    let text: LocalizedStringKey
    var pictureHeight = 250.0
    @ViewBuilder let picture: Picture
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            picture.frame(maxWidth: .infinity).frame(height: pictureHeight).accessibilityHidden(true)
            Text(title).font(.system(size: 26, weight: .semibold)).accessibilityAddTraits(.isHeader)
            Text(text).font(.system(size: 14)).foregroundStyle(.secondary).lineSpacing(3).padding(.top, 8)
            content.padding(.top, 20)
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, 36)
    }
}

extension Color {
    static let duosorBlue = Color(red: 0.04, green: 0.48, blue: 1)

    /// The paper of tiles, keys and menus in the pictures. It stands out from the window in the dark too.
    static let tile = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? NSColor(white: 0.2, alpha: 1) : .white
    })
}

/// A tile that holds an icon in a picture.
struct PictureTile<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        content
            .frame(width: 96, height: 96)
            .background(Color.tile, in: .rect(cornerRadius: 23))
            .shadow(color: Color(red: 0.1, green: 0.3, blue: 0.6).opacity(0.16), radius: 12, y: 6)
    }
}

/// Light blue and cyan that fade into the window.
private struct Sky: View {
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        ZStack {
            glow(isDark ? Color(red: 0, green: 0.5, blue: 0.7) : Color(red: 0.6, green: 0.92, blue: 1), at: UnitPoint(x: 0.1, y: 0))
            glow(isDark ? Color(red: 0.08, green: 0.26, blue: 0.9) : Color(red: 0.5, green: 0.68, blue: 1), at: UnitPoint(x: 0.8, y: 0))
        }
        .opacity(isDark ? 0.5 : 0.9)
        .frame(height: 270)
        .mask(LinearGradient(colors: [.black, .clear], startPoint: .center, endPoint: .bottom))
        .accessibilityHidden(true)
    }

    private var isDark: Bool { colorScheme == .dark }

    private func glow(_ color: Color, at center: UnitPoint) -> some View {
        RadialGradient(colors: [color, color.opacity(0)], center: center, startRadius: 0, endRadius: 330)
    }
}

private struct StepDots: View {
    let step: OnboardingStep

    var body: some View {
        HStack(spacing: 7) {
            ForEach(OnboardingStep.allCases, id: \.self) { other in
                Capsule().fill(.primary.opacity(other == step ? 0.85 : 0.16)).frame(width: other == step ? 20 : 7, height: 7)
            }
        }
        .accessibilityElement()
        .accessibilityLabel("Step \(step.rawValue + 1) of \(OnboardingStep.allCases.count)")
    }
}

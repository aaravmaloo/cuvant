import SwiftUI

struct WelcomeScreen: View {
    private static let examples = ["Find my last invoice", "Turn on dark mode", "Draw how rain forms", "Open my unread emails"]

    @State private var example = 0

    var body: some View {
        OnboardingScreen(
            title: "Welcome to Duosor",
            text: "Say what you want done. Duosor sees your screen, uses its own cursor and does it for you.",
            pictureHeight: 320
        ) {
            VStack(spacing: -14) {
                Blossom(isAwake: true, size: 168).zIndex(1)
                badge
            }
            .padding(.top, 40)
        } content: {
            Text("Setup takes about two minutes.").font(.system(size: 13)).foregroundStyle(.tertiary)
        }
        .task {
            while (try? await Task.sleep(for: .seconds(2.6))) != nil { example = (example + 1) % Self.examples.count }
        }
    }

    /// Looks like the badge the user will talk to.
    private var badge: some View {
        HStack(spacing: 10) {
            Text(Self.examples[example]).font(.system(size: 14, weight: .medium)).contentTransition(.opacity)
            RoundedRectangle(cornerRadius: 2).fill(.white).frame(width: 8, height: 8)
                .frame(width: 20, height: 20).background(.black, in: .circle)
        }
        .foregroundStyle(.black.opacity(0.85))
        .padding(.leading, 18)
        .padding(.trailing, 10)
        .frame(height: 40)
        .background(.white.opacity(0.9), in: .capsule)
        .shadow(color: .black.opacity(0.16), radius: 8, y: 3)
        .animation(.smooth(duration: 0.3), value: example)
        .accessibilityHidden(true)
    }
}

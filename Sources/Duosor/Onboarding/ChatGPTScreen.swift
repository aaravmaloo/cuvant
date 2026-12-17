import SwiftUI

struct ChatGPTScreen: View {
    private static let downloadPage = URL(string: "https://chatgpt.com/download")!

    let account: ChatGPTAccount

    var body: some View {
        OnboardingScreen(
            title: "Connect ChatGPT",
            text: "Duosor thinks with your own ChatGPT plan, so there's nothing extra to pay."
        ) {
            HStack(spacing: 16) {
                PictureTile { Blossom(isAwake: isSignedIn, size: 72) }
                connection
                PictureTile {
                    Image(systemName: isSignedIn ? "person.crop.circle.badge.checkmark" : "person.crop.circle")
                        .font(.system(size: 42, weight: .light)).foregroundStyle(.tint).contentTransition(.symbolEffect(.replace))
                }
            }
            .padding(.top, 20)
        } content: {
            VStack(spacing: 12) { status }.frame(maxWidth: .infinity)
        }
        .animation(.smooth(duration: 0.25), value: account.state)
        .task { await account.check() }
    }

    private var isSignedIn: Bool { if case .signedIn = account.state { true } else { false } }

    private var connection: some View {
        Line().stroke(.tint.opacity(isSignedIn ? 1 : 0.45),
                      style: StrokeStyle(lineWidth: 2.5, lineCap: .round, dash: isSignedIn ? [] : [0.5, 6]))
            .frame(width: 44, height: 3)
    }

    @ViewBuilder private var status: some View {
        switch account.state {
        case .checking:
            ProgressView().controlSize(.small).frame(height: 44)
        case .signedIn(let email, let plan):
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(email).font(.system(size: 14, weight: .medium)).lineLimit(1).truncationMode(.middle)
                    if !plan.isEmpty { Text("ChatGPT \(plan)").font(.system(size: 12)).foregroundStyle(.secondary) }
                }
                Spacer()
                DoneLabel("Connected")
            }
            .padding(.horizontal, 16)
            .frame(height: 58)
            .background(.primary.opacity(0.05), in: .rect(cornerRadius: 14))
            Button("Use another account") { Task { await account.signIn() } }.buttonStyle(.link).font(.system(size: 12))
        case .signedOut:
            signInButton
            note("Opens in your browser. Duosor never sees your password.")
        case .waitingForBrowser:
            HStack(spacing: 10) {
                ProgressView().controlSize(.small)
                Text("Continue in your browser").font(.system(size: 14, weight: .medium))
            }
            .frame(height: 44)
            Button("Open the page again", action: account.openSignInPage).buttonStyle(.link).font(.system(size: 12))
        case .codexMissing:
            Link(destination: Self.downloadPage) { WideLabel("Get the ChatGPT app") }.buttonStyle(.plain)
            HStack(spacing: 4) {
                Text("Duosor needs it on this Mac.").foregroundStyle(.secondary)
                Button("Check again") { Task { await account.check() } }.buttonStyle(.link)
            }
            .font(.system(size: 12))
        case .failed(let reason):
            signInButton
            note(reason)
        }
    }

    private var signInButton: some View {
        Button { Task { await account.signIn() } } label: { WideLabel("Sign in with ChatGPT") }.buttonStyle(.plain)
    }

    private func note(_ text: String) -> some View {
        Text(text).font(.system(size: 12)).foregroundStyle(.secondary).multilineTextAlignment(.center).lineLimit(2)
    }
}

/// The one big button a screen asks for, above the Continue button.
private struct WideLabel: View {
    let title: String
    init(_ title: String) { self.title = title }

    var body: some View {
        Text(title)
            .font(.system(size: 14, weight: .semibold))
            .foregroundStyle(Color(nsColor: .textBackgroundColor))
            .frame(maxWidth: .infinity).frame(height: 44)
            .background(.primary, in: .rect(cornerRadius: 14))
            .contentShape(.rect)
    }
}

/// A green check with a word, for something that is done.
struct DoneLabel: View {
    let title: String
    init(_ title: String) { self.title = title }

    var body: some View {
        Label(title, systemImage: "checkmark").labelStyle(TightLabel()).font(.system(size: 13, weight: .medium)).foregroundStyle(.green)
    }

    private struct TightLabel: LabelStyle {
        func makeBody(configuration: Configuration) -> some View {
            HStack(spacing: 5) { configuration.icon.fontWeight(.semibold); configuration.title }
        }
    }
}

private struct Line: Shape {
    func path(in rect: CGRect) -> Path {
        Path { path in
            path.move(to: CGPoint(x: rect.minX, y: rect.midY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
        }
    }
}

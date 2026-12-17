import SwiftUI

struct GeminiKeyScreen: View {
    let model: OnboardingModel

    @State private var text = ""
    @FocusState private var isFocused: Bool

    var body: some View {
        OnboardingScreen(
            title: "Add a free Gemini key",
            text: "Gemini hears your voice and checks risky steps.\n[Get a key from Google](https://aistudio.google.com/apikey)"
        ) {
            PictureTile {
                Image(systemName: model.key == .saved ? "checkmark" : "key")
                    .font(.system(size: 40, weight: .medium))
                    .foregroundStyle(LinearGradient(colors: [.cyan, .blue], startPoint: .top, endPoint: .bottom))
                    .contentTransition(.symbolEffect(.replace))
            }
            .padding(.top, 20)
        } content: {
            VStack(spacing: 12) {
                field
                Group {
                    if case .rejected(let reason) = model.key {
                        Text(reason).foregroundStyle(.red)
                    } else {
                        Label("Kept in your Mac's Keychain", systemImage: "lock.fill").foregroundStyle(.secondary)
                    }
                }
                .font(.system(size: 12))
            }
            .frame(maxWidth: .infinity)
        }
        .animation(.smooth(duration: 0.25), value: model.key)
        .task(id: text) {
            // Waits for a pause, so typing a key by hand doesn't check every letter.
            guard (try? await Task.sleep(for: .milliseconds(400))) != nil else { return }
            await model.check(key: text)
        }
        .onAppear { isFocused = model.key != .saved }
    }

    private var field: some View {
        HStack {
            SecureField(model.key == .saved ? "Paste another key to replace it" : "Paste your key", text: $text)
                .textFieldStyle(.plain).focused($isFocused).font(.system(size: 14))
            switch model.key {
            case .checking: ProgressView().controlSize(.small)
            case .saved: DoneLabel("Works")
            case .empty, .rejected: EmptyView()
            }
        }
        .padding(.horizontal, 14)
        .frame(height: 46)
        .background(.primary.opacity(0.04), in: .rect(cornerRadius: 12))
        .overlay {
            RoundedRectangle(cornerRadius: 12)
                .strokeBorder(isFocused ? AnyShapeStyle(.tint) : AnyShapeStyle(.primary.opacity(0.12)), lineWidth: isFocused ? 2 : 1)
        }
    }
}

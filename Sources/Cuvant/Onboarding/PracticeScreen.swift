import SwiftUI

/// The user presses the real keys, but nothing is sent and nothing happens on the Mac.
struct PracticeScreen: View {
    let model: OnboardingModel

    @State private var showsTab = false

    var body: some View {
        OnboardingScreen(title: "Two things to know", text: "Try them now. Nothing is sent and no plan usage is spent.") {
            Group {
                if showsTab {
                    Keycap("tab", width: 116, isDown: model.approval.isHolding)
                } else {
                    HStack(spacing: 12) {
                        Keycap("control", width: 96, isDown: model.hasPressedShortcut)
                        Keycap("space", width: 190, isDown: model.hasPressedShortcut)
                    }
                }
            }
            .transition(.opacity)
            .padding(.top, 20)
        } content: {
            VStack(alignment: .leading, spacing: 20) {
                lesson(1, "Press **control + space** to ask for something", isDone: model.hasPressedShortcut)
                HStack {
                    lesson(2, "Hold **tab** to allow a step", isDone: model.hasHeldTab)
                    Spacer()
                    HoldButton(approval: model.approval).opacity(model.isWaitingForTab ? 1 : 0.35).disabled(!model.isWaitingForTab)
                }
                .frame(height: 28)
            }
        }
        .animation(.smooth(duration: 0.3), value: showsTab)
        .animation(.smooth(duration: 0.3), value: model.hasPressedShortcut)
        .animation(.smooth(duration: 0.3), value: model.hasHeldTab)
        .task(id: model.hasPressedShortcut) {
            // The keys stay lit for a moment before the next one takes their place.
            if model.hasPressedShortcut, (try? await Task.sleep(for: .seconds(0.7))) != nil { showsTab = true }
        }
        .task(id: model.isWaitingForTab) { if model.isWaitingForTab { await model.practiseHolding() } }
        .onChange(of: model.isWaitingForTab) { if !model.isWaitingForTab { model.approval.refuse() } }
    }

    private func lesson(_ number: Int, _ text: LocalizedStringKey, isDone: Bool) -> some View {
        HStack(spacing: 12) {
            Image(systemName: isDone ? "checkmark.circle.fill" : "\(number).circle.fill")
                .font(.system(size: 22)).symbolRenderingMode(.palette)
                .foregroundStyle(isDone ? .white : .primary, isDone ? .green : .primary.opacity(0.1))
                .contentTransition(.symbolEffect(.replace))
            Text(text).font(.system(size: 14))
        }
    }
}

private struct Keycap: View {
    let name: String
    let width: Double
    let isDown: Bool

    init(_ name: String, width: Double, isDown: Bool = false) {
        self.name = name
        self.width = width
        self.isDown = isDown
    }

    var body: some View {
        Text(name)
            .font(.system(size: 17, weight: .medium))
            .foregroundStyle(isDown ? AnyShapeStyle(.white) : AnyShapeStyle(.secondary))
            .padding(.bottom, 14)
            .frame(width: width, height: 84, alignment: .bottom)
            .background(isDown ? AnyShapeStyle(.tint) : AnyShapeStyle(Color.tile), in: .rect(cornerRadius: 18))
            .shadow(color: Color(red: 0.1, green: 0.3, blue: 0.6).opacity(0.2), radius: isDown ? 2 : 10, y: isDown ? 1 : 6)
            .scaleEffect(isDown ? 0.96 : 1)
            .animation(.easeOut(duration: 0.12), value: isDown)
            .accessibilityHidden(true)
    }
}

import SwiftUI

struct ReadyScreen: View {
    @Bindable var model: OnboardingModel

    var body: some View {
        OnboardingScreen(
            title: "Duosor is ready", text: "It lives in your menu bar. Press esc twice and it stops straight away."
        ) {
            menu.padding(.top, 20)
        } content: {
            Toggle(isOn: $model.opensAtLogin) {
                Text("Open Duosor when you log in").font(.system(size: 14, weight: .medium)).frame(maxWidth: .infinity, alignment: .leading)
            }
            .toggleStyle(.switch)
            .padding(.horizontal, 16)
            .frame(height: 52)
            .background(.primary.opacity(0.05), in: .rect(cornerRadius: 14))
        }
    }

    /// A picture of the menu, with the icon that opens it.
    private var menu: some View {
        VStack(alignment: .trailing, spacing: 6) {
            Image(systemName: "cursorarrow.rays").font(.system(size: 15, weight: .medium))
                .frame(width: 34, height: 24).background(.primary.opacity(0.12), in: .capsule).padding(.trailing, 18)
            VStack(spacing: 0) {
                item("Start", "control space", isSelected: true)
                item("Stop", "esc esc")
                item("Set Up Duosor…", "")
            }
            .padding(6)
            .frame(width: 270)
            .background(Color.tile, in: .rect(cornerRadius: 14))
            .shadow(color: .black.opacity(0.16), radius: 14, y: 6)
        }
        .accessibilityHidden(true)
    }

    private func item(_ title: String, _ keys: String, isSelected: Bool = false) -> some View {
        HStack {
            Text(title)
            Spacer()
            Text(keys).opacity(0.6)
        }
        .font(.system(size: 13))
        .foregroundStyle(isSelected ? .white : .primary)
        .padding(.horizontal, 10)
        .frame(height: 28)
        .background(isSelected ? AnyShapeStyle(.tint) : AnyShapeStyle(.clear), in: .rect(cornerRadius: 8))
    }
}

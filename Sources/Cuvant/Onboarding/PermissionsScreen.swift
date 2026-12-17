import SwiftUI

struct PermissionsScreen: View {
    let model: OnboardingModel

    var body: some View {
        OnboardingScreen(
            title: "Give Cuvant access", text: "You can change these in System Settings at any time.", pictureHeight: 138
        ) {
            CuvantSign(isAwake: true, size: 72).padding(.top, 24)
        } content: {
            VStack(spacing: 0) {
                ForEach(Permission.allCases) { permission in
                    if permission != Permission.allCases.first { Divider() }
                    row(permission)
                }
            }
        }
        .task { await model.watchPermissions() }
    }

    private func row(_ permission: Permission) -> some View {
        HStack(spacing: 14) {
            Image(systemName: permission.symbol).font(.system(size: 19)).foregroundStyle(.tint).frame(width: 28)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(permission.title).font(.system(size: 14, weight: .semibold))
                Text(permission.reason).font(.system(size: 12)).foregroundStyle(.secondary)
            }
            Spacer()
            if model.allowed.contains(permission) {
                DoneLabel("Allowed")
            } else if permission == .screenRecording, model.needsReopening {
                DoneLabel("Reopen to use")
            } else {
                Button("Allow") { model.allow(permission) }.accessibilityLabel("Allow \(permission.title)")
            }
        }
        .frame(height: 66)
        .animation(.smooth(duration: 0.25), value: model.allowed)
    }
}

private extension Permission {
    var title: String {
        switch self {
        case .microphone: "Microphone"
        case .accessibility: "Accessibility"
        case .screenRecording: "Screen Recording"
        }
    }

    var reason: String {
        switch self {
        case .microphone: "Hears your requests during a session"
        case .accessibility: "Clicks and types for you"
        case .screenRecording: "Sees what's on your screen"
        }
    }

    var symbol: String {
        switch self {
        case .microphone: "mic"
        case .accessibility: "accessibility"
        case .screenRecording: "display"
        }
    }
}

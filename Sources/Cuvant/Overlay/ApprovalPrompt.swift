import SwiftUI

/// The question inside the badge. Each button shows its key, and the Allow button fills up while it is held.
struct ApprovalPrompt: View {
    let question: ApprovalQuestion
    let approval: Approval

    var body: some View {
        HStack(spacing: 6) {
            VStack(alignment: .leading, spacing: 1) {
                Text(question.sentence).lineLimit(2)
                if let detail = question.extraDetail {
                    Text(detail).font(.system(size: 11)).opacity(0.6).lineLimit(1).truncationMode(.middle)
                }
            }
            .padding(.trailing, 8)
            Button(action: approval.refuse) {
                KeyLabel(title: "Cancel", key: "esc", ink: .primary, keyPaper: .primary.opacity(0.08))
                    .background(.primary.opacity(0.07), in: .capsule)
            }
            HoldButton(approval: approval)
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}

struct HoldButton: View {
    private static let release = Animation.easeOut(duration: 0.2)

    let approval: Approval

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        KeyLabel(title: "Allow", key: "hold tab", ink: .white, keyPaper: .white.opacity(0.2))
            .background {
                approval.severity.color
                    .scaleEffect(x: approval.isHolding ? 1 : 0, anchor: .leading)
                    .animation(approval.isHolding ? .linear(duration: approval.holdSeconds) : Self.release,
                               value: approval.isHolding)
                    .background(colorScheme == .dark ? Color.white.opacity(0.2) : .black)
            }
            .clipShape(.capsule)
            .scaleEffect(approval.isHolding ? 0.97 : 1)
            .animation(.easeOut(duration: 0.16), value: approval.isHolding)
            .contentShape(.capsule)
            // Password fields hide the keyboard from other apps, so holding the mouse works too.
            .gesture(DragGesture(minimumDistance: 0).onChanged { _ in approval.startHold() }.onEnded { _ in approval.endHold() })
            .help("Hold Tab, or press and hold here")
    }
}

private struct KeyLabel: View {
    let title: String
    let key: String
    let ink: Color
    let keyPaper: Color

    var body: some View {
        HStack(spacing: 6) {
            Text(title)
            Text(key).font(.system(size: 11, weight: .medium)).padding(.horizontal, 6).frame(height: 16)
                .background(keyPaper, in: .capsule)
        }
        .font(.system(size: 12, weight: .medium))
        .foregroundStyle(ink)
        .padding(.leading, 10)
        .padding(.trailing, 5)
        .frame(height: 26)
        .fixedSize()
    }
}

private extension ApprovalQuestion {
    var sentence: String { title.prefix(1).uppercased() + title.dropFirst() + "?" }

    /// What is on the screen, unless the question already says it.
    var extraDetail: String? { detail.isEmpty || title.localizedCaseInsensitiveContains(detail) ? nil : detail }
}

private extension Severity {
    var color: Color {
        switch self {
        case .none, .low: Color(red: 0, green: 0.45, blue: 1)
        case .medium: Color(red: 0.78, green: 0.37, blue: 0)
        case .high: Color(red: 0.84, green: 0.13, blue: 0.16)
        }
    }
}

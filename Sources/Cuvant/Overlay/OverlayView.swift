import SwiftUI

/// One display's share of the overlay: the agent's cursor and its answer.
struct OverlayView: View {
    private static let answerSize = 21.0

    let model: OverlayModel
    let bounds: CGRect
    let glide: Duration

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color.clear
            if !model.words.isEmpty, bounds.contains(model.wordsPosition) {
                InkText(text: model.words, size: Self.answerSize, ink: .white, paper: .black, cornerRadius: 23,
                        isWriting: model.isWriting)
                    .frame(width: bounds.width, alignment: .center)
                    .offset(x: model.wordsPosition.x - bounds.midX, y: model.wordsPosition.y - bounds.minY)
                    .transition(.opacity)
            }
            if let cursor = model.cursor, bounds.contains(cursor) {
                AgentCursor(clicks: model.clicks, lean: model.lean, moves: model.moves, glide: glide / .seconds(1))
                    .offset(x: cursor.x - bounds.minX, y: cursor.y - bounds.minY)
                    .transition(.opacity)
            }
        }
        .animation(.smooth(duration: glide / .seconds(1)), value: model.cursor)
        .animation(.easeOut(duration: 0.2), value: model.words.isEmpty)
        .ignoresSafeArea()
    }
}

/// The agent's own pointer, as long as the user's. Its tip is the top-left corner.
private struct AgentCursor: View {
    /// Makes the mark as long from tip to tail as the macOS arrow at its normal size.
    private static let normalSize = 17.8
    nonisolated private static let tip = UnitPoint(x: CuvantMark.smallTip, y: CuvantMark.smallTip)

    let clicks: Int
    let lean: Double
    let moves: Int
    let glide: Double

    /// The pointer size in System Settings, Accessibility, Display. It is missing until the user changes it.
    @AppStorage("mouseDriverCursorSize", store: UserDefaults(suiteName: "com.apple.universalaccess")) private var pointerScale = 1.0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hasAppeared = false

    private var size: Double { Self.normalSize * pointerScale }

    var body: some View {
        CuvantMark.small
            .fill(.black)
            .background {
                CuvantMark.small.stroke(.white, style: StrokeStyle(lineWidth: size * 0.1, lineJoin: .round))
            }
            .frame(width: size, height: size)
            .keyframeAnimator(initialValue: 1.0, trigger: clicks) { mark, scale in
                mark.scaleEffect(scale, anchor: Self.tip)
            } keyframes: { _ in
                CubicKeyframe(0.78, duration: 0.08)
                SpringKeyframe(1, duration: 0.35, spring: .bouncy)
            }
            .keyframeAnimator(initialValue: 0.0, trigger: moves) { mark, degrees in
                mark.rotationEffect(.degrees(degrees), anchor: Self.tip)
            } keyframes: { _ in
                CubicKeyframe(reduceMotion ? 0 : lean, duration: glide * 0.4)
                SpringKeyframe(0, duration: glide * 0.6 + 0.25, spring: .bouncy)
            }
            .scaleEffect(hasAppeared ? 1 : 0.2, anchor: Self.tip)
            .offset(x: -CuvantMark.smallTip * size, y: -CuvantMark.smallTip * size)
            .shadow(color: .black.opacity(0.3), radius: size * 0.1, y: size * 0.05)
            .background(alignment: .topLeading) { ripple }
            .animation(.spring(duration: 0.35, bounce: 0.35), value: hasAppeared)
            .animation(.smooth(duration: 0.25), value: pointerScale)
            .onAppear { hasAppeared = true }
    }

    /// The white edge keeps it visible on dark windows.
    private var ripple: some View {
        let width = size * 1.4
        return Circle()
            .stroke(.white.opacity(0.8), lineWidth: 3.5)
            .overlay { Circle().stroke(.black.opacity(0.7), lineWidth: 1.5) }
            .frame(width: width, height: width)
            .keyframeAnimator(initialValue: 1.0, trigger: clicks) { ring, progress in
                ring.scaleEffect(0.3 + progress).opacity(1 - progress)
            } keyframes: { _ in
                MoveKeyframe(0)
                CubicKeyframe(1, duration: 0.4)
            }
            .offset(x: -width / 2, y: -width / 2)
    }
}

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
                AgentCursor(clicks: model.clicks)
                    .offset(x: cursor.x - bounds.minX, y: cursor.y - bounds.minY)
                    .transition(.opacity)
            }
        }
        .animation(.smooth(duration: glide / .seconds(1)), value: model.cursor)
        .animation(.easeOut(duration: 0.2), value: model.words.isEmpty)
        .ignoresSafeArea()
    }
}

/// The agent's own pointer. Its tip is the top-left corner.
private struct AgentCursor: View {
    let clicks: Int

    var body: some View {
        PointerShape()
            .fill(.black)
            .stroke(.black, style: StrokeStyle(lineWidth: 3, lineJoin: .round))
            .background {
                PointerShape().stroke(.white, style: StrokeStyle(lineWidth: 6, lineJoin: .round))
            }
            .frame(width: 17, height: 18)
            .shadow(color: .black.opacity(0.3), radius: 3, y: 1.5)
            .background(alignment: .topLeading) {
                Circle()
                    .stroke(.black.opacity(0.55), lineWidth: 2)
                    .frame(width: 34, height: 34)
                    .keyframeAnimator(initialValue: 1.0, trigger: clicks) { ring, progress in
                        ring.scaleEffect(0.3 + progress).opacity(1 - progress)
                    } keyframes: { _ in
                        MoveKeyframe(0)
                        CubicKeyframe(1, duration: 0.35)
                    }
                    .offset(x: -17, y: -17)
            }
    }
}

/// A pointer with a short, notched tail.
struct PointerShape: Shape {
    func path(in rect: CGRect) -> Path {
        Path { path in
            path.move(to: rect.origin)
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY + rect.height * 0.4))
            path.addLine(to: CGPoint(x: rect.minX + rect.width * 0.56, y: rect.minY + rect.height * 0.58))
            path.addLine(to: CGPoint(x: rect.minX + rect.width * 0.36, y: rect.maxY))
            path.closeSubpath()
        }
    }
}

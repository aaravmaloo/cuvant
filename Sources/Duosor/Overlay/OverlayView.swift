import SwiftUI

/// One display's share of the overlay.
struct OverlayView: View {
    let model: OverlayModel
    let bounds: CGRect
    let glide: Duration

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color.clear
            ForEach(model.drawings, id: \.self) { DrawingView(drawing: $0, origin: bounds.origin) }
            if let cursor = model.cursor, bounds.contains(cursor) {
                AgentCursor(model: model, position: local(cursor), area: bounds.size)
                    .transition(.opacity.combined(with: .scale(scale: 0.6)))
            }
        }
        .animation(.smooth(duration: glide / .seconds(1)), value: model.cursor)
        .animation(.easeOut(duration: 0.2), value: model.drawings)
        .ignoresSafeArea()
    }

    private func local(_ point: CGPoint) -> CGPoint {
        CGPoint(x: point.x - bounds.minX, y: point.y - bounds.minY)
    }
}

/// The agent's pointer, with what it is writing beside it.
private struct AgentCursor: View {
    private static let bubbleWidth = 320.0
    private static let bubbleGap = 24.0

    let model: OverlayModel
    let position: CGPoint
    let area: CGSize

    @State private var bubble = CGSize.zero

    var body: some View {
        ZStack(alignment: .topLeading) {
            Circle()
                .stroke(OverlayStyle.accent, lineWidth: 3)
                .frame(width: 36, height: 36)
                .keyframeAnimator(initialValue: 1.0, trigger: model.clicks) { ring, progress in
                    ring.scaleEffect(0.3 + progress).opacity(1 - progress)
                } keyframes: { _ in
                    MoveKeyframe(0)
                    CubicKeyframe(1, duration: 0.35)
                }
                .offset(x: position.x - 18, y: position.y - 18)

            PointerShape()
                .fill(OverlayStyle.accent)
                .stroke(.white, style: StrokeStyle(lineWidth: 2.5, lineJoin: .round))
                .frame(width: 22, height: 24)
                .shadow(color: .black.opacity(0.35), radius: 4, y: 2)
                .offset(x: position.x, y: position.y)

            if model.isThinking || !model.words.isEmpty {
                words
                    .onGeometryChange(for: CGSize.self, of: \.size) { bubble = $0 }
                    .offset(bubbleOffset)
            }
        }
    }

    private var words: some View {
        Group {
            if model.words.isEmpty {
                Image(systemName: "ellipsis").symbolEffect(.variableColor.iterative)
                    .accessibilityLabel("Thinking")
            } else {
                Text(model.words).frame(maxWidth: Self.bubbleWidth, alignment: .leading)
            }
        }
        .fixedSize(horizontal: model.words.count < 40, vertical: true)
        .labelStyle()
    }

    /// Below and right of the pointer, or on the other side near an edge.
    private var bubbleOffset: CGSize {
        let fitsRight = position.x + Self.bubbleGap + bubble.width < area.width
        let fitsBelow = position.y + Self.bubbleGap + bubble.height < area.height
        return CGSize(
            width: fitsRight ? position.x + Self.bubbleGap : max(0, position.x - bubble.width - 8),
            height: fitsBelow ? position.y + Self.bubbleGap : max(0, position.y - bubble.height - 8))
    }
}

private struct DrawingView: View {
    let drawing: Drawing
    let origin: CGPoint

    @State private var progress = 0.0

    var body: some View {
        Group {
            switch drawing {
            case .circle(let frame): line(Path(ellipseIn: frame.offsetBy(dx: -origin.x, dy: -origin.y)))
            case .arrow(let start, let end): line(arrow(from: local(start), to: local(end)))
            case .note(let text, let point):
                Text(text).fixedSize(horizontal: text.count < 40, vertical: true)
                    .frame(maxWidth: 320, alignment: .leading)
                    .labelStyle()
                    .offset(x: local(point).x, y: local(point).y)
            }
        }
        .onAppear { withAnimation(.easeOut(duration: 0.35)) { progress = 1 } }
    }

    /// A white edge keeps the line visible on any background.
    private func line(_ path: Path) -> some View {
        ZStack {
            path.trim(to: progress).stroke(.white, style: StrokeStyle(lineWidth: 7, lineCap: .round, lineJoin: .round))
            path.trim(to: progress)
                .stroke(OverlayStyle.accent, style: StrokeStyle(lineWidth: 4, lineCap: .round, lineJoin: .round))
        }
    }

    private func arrow(from start: CGPoint, to end: CGPoint) -> Path {
        let angle = atan2(end.y - start.y, end.x - start.x)
        func barb(_ turn: Double) -> CGPoint {
            CGPoint(x: end.x - 18 * cos(angle + turn), y: end.y - 18 * sin(angle + turn))
        }
        return Path { path in
            path.move(to: start)
            path.addLine(to: end)
            path.move(to: barb(0.5))
            path.addLine(to: end)
            path.addLine(to: barb(-0.5))
        }
    }

    private func local(_ point: CGPoint) -> CGPoint { CGPoint(x: point.x - origin.x, y: point.y - origin.y) }
}

/// A pointer with rounded proportions. Its tip is the top-left corner.
private struct PointerShape: Shape {
    func path(in rect: CGRect) -> Path {
        Path { path in
            path.move(to: rect.origin)
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY + rect.height * 0.42))
            path.addLine(to: CGPoint(x: rect.minX + rect.width * 0.48, y: rect.minY + rect.height * 0.54))
            path.addLine(to: CGPoint(x: rect.minX + rect.width * 0.3, y: rect.maxY))
            path.closeSubpath()
        }
    }
}

enum OverlayStyle {
    static let accent = Color(red: 0.08, green: 0.48, blue: 1)
}

private extension View {
    /// White on near-black, so the text can be read over any app.
    func labelStyle() -> some View {
        font(.system(size: 15, weight: .medium))
            .foregroundStyle(.white)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(.black.opacity(0.82), in: .rect(cornerRadius: 14))
            .shadow(color: .black.opacity(0.25), radius: 8, y: 3)
    }
}

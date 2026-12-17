import SwiftUI

/// One display's share of the canvas.
struct CanvasView: View {
    let canvas: Canvas
    let bounds: CGRect

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color.clear
            ForEach(canvas.items) { item in
                switch item.content {
                case .label(let label): LabelItem(label: label, item: item, origin: bounds.origin)
                case .strokes(let strokes): StrokesItem(strokes: strokes, item: item, origin: bounds.origin, area: bounds.size)
                }
            }
        }
        .ignoresSafeArea()
    }
}

private struct LabelItem: View {
    let label: SketchLabel
    let item: Canvas.Item
    let origin: CGPoint

    var body: some View {
        InkText(text: label.text, size: label.size, ink: label.ink.color, paper: label.paper?.color,
                isWriting: item.isWriting)
            .overlay { if item.isSelected { SelectionFrame().padding(-10) } }
            .offset(x: label.position.x - origin.x, y: label.position.y - origin.y)
    }
}

/// Text with the pen's dot at its end while it is being written.
struct InkText: View {
    static let maxWidthInEms = 26.0

    let text: String
    let size: Double
    let ink: Color
    let paper: Color?
    var cornerRadius: Double?
    let isWriting: Bool

    var body: some View {
        WrappingWidth(limit: size * Self.maxWidthInEms) {
            (Text(text) + Text(isWriting ? "\u{2009}●" : ""))
                .font(.system(size: size))
                .lineSpacing(size * 0.12)
                .foregroundStyle(ink)
        }
            .padding(.horizontal, paper == nil ? 0 : size * 0.5)
            .padding(.vertical, paper == nil ? 0 : size * 0.28)
            .background(paper ?? .clear, in: .rect(cornerRadius: cornerRadius ?? size * 0.38))
            .shadow(color: .black.opacity(paper == nil ? 0 : 0.18), radius: 6, y: 2)
    }
}

/// Wraps text at the limit and is only as wide as its longest line. A frame with a maximum width would fill it.
private struct WrappingWidth: Layout {
    let limit: Double

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        subviews.first?.sizeThatFits(.init(width: limit, height: nil)) ?? .zero
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: bounds.origin, proposal: .init(width: limit, height: nil))
    }
}

private struct StrokesItem: View {
    let strokes: [Canvas.DrawnStroke]
    let item: Canvas.Item
    let origin: CGPoint
    let area: CGSize

    var body: some View {
        let box = Canvas.bounds(of: strokes).offsetBy(dx: -origin.x, dy: -origin.y)
        ZStack(alignment: .topLeading) {
            ForEach(strokes) { StrokeView(drawn: $0, origin: origin) }
            if item.isSelected {
                SelectionFrame().frame(width: box.width + 24, height: box.height + 24)
                    .offset(x: box.minX - 12, y: box.minY - 12)
            }
        }
        .frame(width: area.width, height: area.height, alignment: .topLeading)
        .scaleEffect(item.scale, anchor: UnitPoint(x: box.minX / area.width, y: box.minY / area.height))
        .offset(item.offset)
    }
}

/// Draws the line first, then lets the fill flow in.
private struct StrokeView: View {
    let drawn: Canvas.DrawnStroke
    let origin: CGPoint

    @State private var progress = 0.0
    @State private var fillOpacity = 0.0

    var body: some View {
        let stroke = drawn.stroke
        let path = stroke.path.offsetBy(dx: -origin.x, dy: -origin.y)
        ZStack {
            if let fill = stroke.fill { path.fill(fill.color).opacity(fillOpacity) }
            if let ink = stroke.ink {
                path.trim(to: progress)
                    .stroke(ink.color, style: StrokeStyle(lineWidth: stroke.width, lineCap: .round, lineJoin: .round))
            }
        }
        .onAppear {
            withAnimation(.easeInOut(duration: drawn.seconds)) { progress = 1 }
            withAnimation(.easeOut(duration: 0.25).delay(stroke.ink == nil ? 0 : drawn.seconds * 0.6)) { fillOpacity = 1 }
        }
    }
}

/// A dashed frame that is drawn around an item while it changes.
private struct SelectionFrame: View {
    @State private var progress = 0.0

    var body: some View {
        ZStack {
            Rectangle().trim(to: progress).stroke(.white, lineWidth: 1)
            Rectangle().trim(to: progress).stroke(.black, style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
        }
        .onAppear { withAnimation(.easeOut(duration: 0.2)) { progress = 1 } }
    }
}

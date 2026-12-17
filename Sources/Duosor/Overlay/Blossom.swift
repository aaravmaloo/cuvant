import SwiftUI

/// Duosor's sign: a soft blue blossom around its pointer. It turns brighter and livelier while it works.
struct Blossom: View {
    private static let secondsPerTurn = 14.0

    let isAwake: Bool
    var size = 56.0

    private var scale: Double { size / 56 }

    var body: some View {
        ZStack {
            TimelineView(.animation(minimumInterval: 1 / 30)) { context in
                let time = context.date.timeIntervalSinceReferenceDate
                let angle = Angle.degrees(time.remainder(dividingBy: Self.secondsPerTurn) / Self.secondsPerTurn * 360)
                let breath = isAwake ? 1 + 0.03 * sin(time * 4) : 1
                ZStack {
                    BlossomShape().fill(Color(red: 0.72, green: 0.95, blue: 1).opacity(0.75)).blur(radius: 0.8 * scale)
                    BlossomShape()
                        .fill(LinearGradient(colors: [Color(red: 0.16, green: 0.86, blue: 0.97), Color(red: 0, green: 0.4, blue: 1)],
                                             startPoint: UnitPoint(x: 0.5, y: 0.1).rotated(by: -angle),
                                             endPoint: UnitPoint(x: 0.5, y: 0.95).rotated(by: -angle)))
                        .padding(3.5 * scale)
                        .blur(radius: 2 * scale)
                }
                .rotationEffect(angle)
                .scaleEffect(breath)
            }
            .saturation(isAwake ? 1 : 0.6)
            PointerShape()
                .fill(Color(red: 0.02, green: 0.16, blue: 0.26))
                .stroke(Color(red: 0.02, green: 0.16, blue: 0.26), style: StrokeStyle(lineWidth: 4 * scale, lineJoin: .round))
                .frame(width: 14 * scale, height: 14 * scale)
                .offset(x: scale, y: scale)
        }
        .frame(width: size, height: size)
        .shadow(color: .black.opacity(0.12), radius: 5, y: 2)
        .animation(.easeInOut(duration: 0.4), value: isAwake)
        .accessibilityHidden(true)
    }
}

/// Six round petals.
private struct BlossomShape: Shape {
    func path(in rect: CGRect) -> Path {
        let radius = min(rect.width, rect.height) / 2
        let petal = radius * 0.4
        return Path { path in
            path.addEllipse(in: CGRect(x: rect.midX, y: rect.midY, width: 0, height: 0).insetBy(dx: -radius * 0.75, dy: -radius * 0.75))
            for index in 0..<6 {
                let angle = Double(index) / 6 * 2 * .pi
                let center = CGPoint(x: rect.midX + cos(angle) * (radius - petal), y: rect.midY + sin(angle) * (radius - petal))
                path.addEllipse(in: CGRect(origin: center, size: .zero).insetBy(dx: -petal, dy: -petal))
            }
        }
    }
}

private extension UnitPoint {
    /// Turns the point around the center, so a gradient can stay upright in a turning shape.
    func rotated(by angle: Angle) -> UnitPoint {
        let dx = x - 0.5, dy = y - 0.5
        return UnitPoint(x: 0.5 + dx * cos(angle.radians) - dy * sin(angle.radians),
                         y: 0.5 + dx * sin(angle.radians) + dy * cos(angle.radians))
    }
}

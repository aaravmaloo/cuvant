import CoreGraphics
import Foundation
import SwiftUI

/// Reads the `d` attribute of an SVG path. The grammar is in section 9.3 of the SVG 2 specification.
enum SVGPath {
    static func parse(_ text: String) throws -> Path {
        var reader = Reader(text: Array(text.unicodeScalars))
        var path = Path()
        var start = CGPoint.zero
        var current = CGPoint.zero
        var command: Unicode.Scalar?
        /// The previous control point, which S and T mirror.
        var cubicControl: CGPoint?
        var quadControl: CGPoint?

        while reader.hasMore {
            if let next = reader.command() {
                command = next
            } else if command == "M" {
                command = "L"
            } else if command == "m" {
                command = "l"
            }
            guard let command else { throw DuosorError("A path starts with M.") }
            let letter = Character(command).uppercased()
            let origin = command.properties.isLowercase ? current : .zero
            guard letter == "M" || !path.isEmpty else { throw DuosorError("A path starts with M.") }

            func number() throws -> Double { try reader.number() }
            func point() throws -> CGPoint { CGPoint(x: origin.x + (try number()), y: origin.y + (try number())) }
            func mirrored(_ control: CGPoint?) -> CGPoint {
                control.map { CGPoint(x: 2 * current.x - $0.x, y: 2 * current.y - $0.y) } ?? current
            }
            var nextCubic: CGPoint?
            var nextQuad: CGPoint?

            switch letter {
            case "M":
                current = try point()
                start = current
                path.move(to: current)
            case "L":
                current = try point()
                path.addLine(to: current)
            case "H":
                current.x = origin.x + (try number())
                path.addLine(to: current)
            case "V":
                current.y = origin.y + (try number())
                path.addLine(to: current)
            case "C", "S":
                let first = letter == "C" ? try point() : mirrored(cubicControl)
                let second = try point()
                current = try point()
                path.addCurve(to: current, control1: first, control2: second)
                nextCubic = second
            case "Q", "T":
                let control = letter == "Q" ? try point() : mirrored(quadControl)
                current = try point()
                path.addQuadCurve(to: current, control: control)
                nextQuad = control
            case "A":
                let radii = CGSize(width: abs(try number()), height: abs(try number()))
                let rotation = try number() * .pi / 180
                let isLarge = try reader.flag()
                let isClockwise = try reader.flag()
                let end = try point()
                addArc(to: &path, from: current, end: end, radii: radii, rotation: rotation,
                       isLarge: isLarge, isClockwise: isClockwise)
                current = end
            case "Z":
                path.closeSubpath()
                current = start
                // Z takes no numbers, so any that follow are an error rather than another Z.
                guard !reader.hasMore || reader.isAtCommand else { throw DuosorError("Unexpected number after Z.") }
            default: throw DuosorError("Unknown path command \(command).")
            }
            cubicControl = nextCubic
            quadControl = nextQuad
        }
        guard !path.isEmpty else { throw DuosorError("The path is empty.") }
        return path
    }

    /// Finds the arc's center as in appendix B.2.4 of the specification, then draws it as part of a unit circle.
    private static func addArc(to path: inout Path, from start: CGPoint, end: CGPoint, radii: CGSize, rotation: Double,
                               isLarge: Bool, isClockwise: Bool) {
        guard start != end else { return }
        guard radii.width > 0, radii.height > 0 else { return path.addLine(to: end) }
        let dx = (start.x - end.x) / 2, dy = (start.y - end.y) / 2
        let x = cos(rotation) * dx + sin(rotation) * dy
        let y = -sin(rotation) * dx + cos(rotation) * dy
        // Radii too small to reach both ends grow until they do.
        let growth = max(1, sqrt(x * x / (radii.width * radii.width) + y * y / (radii.height * radii.height)))
        let rx = radii.width * growth, ry = radii.height * growth
        let denominator = rx * rx * y * y + ry * ry * x * x
        let factor = sqrt(max(0, rx * rx * ry * ry - denominator) / denominator) * (isLarge == isClockwise ? -1 : 1)
        let centerX = factor * rx * y / ry, centerY = -factor * ry * x / rx
        let center = CGPoint(
            x: cos(rotation) * centerX - sin(rotation) * centerY + (start.x + end.x) / 2,
            y: sin(rotation) * centerX + cos(rotation) * centerY + (start.y + end.y) / 2)
        let from = atan2((y - centerY) / ry, (x - centerX) / rx)
        var sweep = atan2((-y - centerY) / ry, (-x - centerX) / rx) - from
        if isClockwise, sweep < 0 { sweep += 2 * .pi }
        if !isClockwise, sweep > 0 { sweep -= 2 * .pi }
        let ellipse = CGAffineTransform(translationX: center.x, y: center.y).rotated(by: rotation).scaledBy(x: rx, y: ry)
        path.addRelativeArc(center: .zero, radius: 1, startAngle: .radians(from), delta: .radians(sweep), transform: ellipse)
    }

    private struct Reader {
        let text: [Unicode.Scalar]
        var index = 0

        var hasMore: Bool { mutating get { skipSeparators(); return index < text.count } }
        var isAtCommand: Bool { mutating get { hasMore && text[index].properties.isAlphabetic } }

        mutating func command() -> Unicode.Scalar? {
            guard isAtCommand else { return nil }
            defer { index += 1 }
            return text[index]
        }

        /// Numbers can touch: "1.5.5-2" is 1.5, 0.5 and -2.
        mutating func number() throws -> Double {
            skipSeparators()
            let start = index
            if index < text.count, text[index] == "-" || text[index] == "+" { index += 1 }
            skipDigits()
            if index < text.count, text[index] == "." {
                index += 1
                skipDigits()
            }
            if index + 1 < text.count, text[index] == "e" || text[index] == "E" {
                index += 1
                if text[index] == "-" || text[index] == "+" { index += 1 }
                skipDigits()
            }
            var digits = String.UnicodeScalarView()
            digits.append(contentsOf: text[start..<index])
            guard let value = Double(String(digits)) else { throw DuosorError("Expected a number in the path.") }
            return value
        }

        /// Flags can be written without a space, as in "a5 5 0 0110 10".
        mutating func flag() throws -> Bool {
            guard hasMore, text[index] == "0" || text[index] == "1" else { throw DuosorError("Expected 0 or 1 in the path.") }
            defer { index += 1 }
            return text[index] == "1"
        }

        private mutating func skipSeparators() {
            while index < text.count, text[index] == "," || text[index].properties.isWhitespace { index += 1 }
        }
        private mutating func skipDigits() {
            while index < text.count, ("0"..."9").contains(text[index]) { index += 1 }
        }
    }
}

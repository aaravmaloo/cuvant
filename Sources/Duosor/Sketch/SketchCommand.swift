import AppKit
import Foundation
import SwiftUI

/// One thing the brain does on its canvas over the user's apps. Positions are pixels of the latest screenshot
/// until `placed(on:)` turns them into global points.
enum SketchCommand: Equatable {
    /// Names the task in the badge. It is not drawn on the canvas.
    case title(String)
    case write(id: String, SketchLabel)
    case stroke(id: String, SketchStroke)
    /// A box that fits around other items, drawn behind them.
    case box(id: String, around: [String], ink: SketchColor?, fill: SketchColor?)
    case change(id: String, SketchChange)
    /// Without an id, everything goes.
    case erase(id: String?)

    /// Reads one line the brain wrote, such as `{"write":"title","at":[40,60],"text":"Hello"}`.
    init(line: String) throws {
        let fields = try JSONDecoder().decode(Fields.self, from: Data(line.utf8))
        if let title = fields.title {
            self = .title(title)
        } else if let id = fields.write {
            let size = fields.size ?? SketchLabel.defaultSize
            let ink = SketchColor(fields.color)
            // Text without any colors has to be readable over whatever is under it.
            let paper = fields.background == nil && ink == nil ? SketchColor("white") : SketchColor(fields.background)
            self = .write(id: id, SketchLabel(
                text: try fields.need(fields.text, "text"), position: try fields.point(fields.at, "at"),
                size: size, ink: ink ?? SketchColor("black")!, paper: paper))
        } else if let id = fields.stroke {
            let fill = SketchColor(fields.fill)
            self = .stroke(id: id, SketchStroke(
                path: try SVGPath.parse(fields.need(fields.d, "d")),
                ink: SketchColor(fields.color) ?? (fill == nil ? SketchColor("black") : nil),
                fill: fill, width: fields.width ?? SketchStroke.defaultWidth))
        } else if let id = fields.arrow {
            self = .stroke(id: id, SketchStroke(
                path: SketchStroke.arrow(from: try fields.point(fields.from, "from"), to: try fields.point(fields.to, "to")),
                ink: SketchColor(fields.color) ?? SketchColor("teal"), fill: nil,
                width: fields.width ?? SketchStroke.arrowWidth))
        } else if let id = fields.circle {
            guard let box = fields.around, box.count == 4, box[2] > box[0], box[3] > box[1] else {
                throw DuosorError("circle needs around: [left, top, right, bottom].")
            }
            let target = CGRect(x: box[0], y: box[1], width: box[2] - box[0], height: box[3] - box[1])
            self = .stroke(id: id, SketchStroke(
                path: Path(ellipseIn: target.insetBy(dx: -target.width * 0.2 - 4, dy: -target.height * 0.2 - 4)),
                ink: SketchColor(fields.color) ?? SketchColor("red"), fill: nil,
                width: fields.width ?? SketchStroke.defaultWidth))
        } else if let id = fields.box {
            self = .box(id: id, around: try fields.need(fields.items, "items"),
                        ink: SketchColor(fields.color), fill: SketchColor(fields.fill))
        } else if let id = fields.change {
            self = .change(id: id, SketchChange(
                position: try fields.at.map { try fields.point($0, "at") }, scale: fields.scale, text: fields.text,
                ink: SketchColor(fields.color), paper: SketchColor(fields.background),
                removesPaper: fields.background == "none"))
        } else if let id = fields.erase {
            self = .erase(id: id == "all" ? nil : id)
        } else {
            throw DuosorError("Unknown drawing command.")
        }
    }

    func placed(on screenshot: Screenshot) -> SketchCommand {
        let scale = screenshot.displayBounds.width / screenshot.pixelSize.width
        let transform = CGAffineTransform(
            a: scale, b: 0, c: 0, d: scale, tx: screenshot.displayBounds.minX, ty: screenshot.displayBounds.minY)
        switch self {
        case .write(let id, var label):
            label.position = label.position.applying(transform)
            label.size *= scale
            return .write(id: id, label)
        case .stroke(let id, var stroke):
            stroke.path = stroke.path.applying(transform)
            stroke.width *= scale
            return .stroke(id: id, stroke)
        case .change(let id, var change):
            change.position = change.position?.applying(transform)
            return .change(id: id, change)
        case .title, .box, .erase: return self
        }
    }

    private struct Fields: Decodable {
        let title, write, stroke, arrow, circle, box, change, erase: String?
        let items: [String]?
        let text, d, color, fill, background: String?
        let at, from, to, around: [Double]?
        let size, width, scale: Double?

        func need<Value>(_ value: Value?, _ name: String) throws -> Value {
            guard let value else { throw DuosorError("Missing \(name).") }
            return value
        }

        func point(_ values: [Double]?, _ name: String) throws -> CGPoint {
            guard let values, values.count == 2 else { throw DuosorError("\(name) must be [x, y].") }
            return CGPoint(x: values[0], y: values[1])
        }
    }
}

struct SketchLabel: Equatable {
    static let defaultSize = 24.0

    var text: String
    /// The top-left corner.
    var position: CGPoint
    var size: Double
    var ink: SketchColor
    var paper: SketchColor?

    /// The area the text covers, measured the way `InkText` lays it out.
    var bounds: CGRect {
        let text = NSAttributedString(string: text, attributes: [.font: NSFont.systemFont(ofSize: size)])
        let width = size * InkText.maxWidthInEms
        let area = text.boundingRect(with: CGSize(width: width, height: .infinity), options: .usesLineFragmentOrigin)
        return CGRect(origin: position, size: area.size)
    }
}

struct SketchStroke: Equatable {
    static let defaultWidth = 3.0
    static let arrowWidth = 2.0

    var path: Path
    var ink: SketchColor?
    var fill: SketchColor?
    var width: Double

    /// Leaves and arrives level, with a soft bend between, and ends in an open head.
    static func arrow(from start: CGPoint, to end: CGPoint) -> Path {
        let isLevel = abs(end.x - start.x) >= abs(end.y - start.y)
        let reach = isLevel ? CGVector(dx: (end.x - start.x) * 0.55, dy: 0) : CGVector(dx: 0, dy: (end.y - start.y) * 0.55)
        let angle = atan2(reach.dy, reach.dx)
        let head = min(16, max(8, hypot(end.x - start.x, end.y - start.y) * 0.15))
        func barb(_ turn: Double) -> CGPoint {
            CGPoint(x: end.x - head * cos(angle + turn), y: end.y - head * sin(angle + turn))
        }
        return Path { path in
            path.move(to: start)
            path.addCurve(to: end, control1: CGPoint(x: start.x + reach.dx, y: start.y + reach.dy),
                          control2: CGPoint(x: end.x - reach.dx, y: end.y - reach.dy))
            path.move(to: barb(0.5))
            path.addLine(to: end)
            path.addLine(to: barb(-0.5))
        }
    }
}

struct SketchChange: Equatable {
    var position: CGPoint?
    /// Relative to the size it has now.
    var scale: Double?
    var text: String?
    var ink: SketchColor?
    var paper: SketchColor?
    var removesPaper = false
}

struct SketchColor: Equatable {
    private static let names: [String: UInt32] = [
        "black": 0x0B0B0D, "white": 0xFFFFFF, "gray": 0x8E8E93, "red": 0xF0143C, "orange": 0xFF9500,
        "yellow": 0xFFCC00, "green": 0x32D74B, "teal": 0x28C3D4, "blue": 0x0A84FF, "purple": 0xAF52DE,
        "pink": 0xFF4F8B, "brown": 0xA2845E,
    ]

    let hex: UInt32

    /// A name from the list above, "#rgb" or "#rrggbb". Anything else, such as "none", is no color.
    init?(_ text: String?) {
        guard let text = text?.lowercased() else { return nil }
        if let hex = Self.names[text] {
            self.hex = hex
            return
        }
        var digits = text.drop { $0 == "#" }.map(String.init)
        if digits.count == 3 { digits = digits.map { $0 + $0 } }
        guard text.hasPrefix("#"), let hex = UInt32(digits.joined(), radix: 16), digits.joined().count == 6 else { return nil }
        self.hex = hex
    }

    var color: Color {
        Color(red: Double(hex >> 16 & 0xFF) / 255, green: Double(hex >> 8 & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
    }
}

import Observation
import SwiftUI

/// Everything the brain has drawn. Items stay until they are erased, and can be changed by their id.
@MainActor
@Observable
final class Canvas {
    struct Item: Identifiable {
        enum Content {
            case label(SketchLabel)
            case strokes([DrawnStroke])
        }
        let id: String
        var content: Content
        /// Strokes keep the path they were drawn with and are moved and sized as a group.
        var offset = CGSize.zero
        var scale = 1.0
        /// Shown while the brain changes the item.
        var isSelected = false
        /// True while the pen is still writing the text.
        var isWriting = false
    }

    struct DrawnStroke: Identifiable {
        let id: Int
        var stroke: SketchStroke
        let seconds: Double
    }

    private(set) var items: [Item] = []
    private var strokeCount = 0

    private static let charactersPerSecond = 55.0
    private static let pointsPerSecond = 2600.0
    private static let strokeSeconds = 0.06...0.5
    private static let boxPadding = CGSize(width: 26, height: 20)
    private static let boxRadius = 14.0
    private static let selectionPause = Duration.milliseconds(280)

    func clear() { items = [] }

    /// Draws one command, taking as long as the pen needs. `hurry` is how many more are already waiting.
    func perform(_ command: SketchCommand, hurry: Int) async throws {
        let speed = 1 + Double(hurry) / 3
        switch command {
        case .title: break
        case .write(let id, let label):
            remove(id)
            items.append(Item(id: id, content: .label(label)))
            try await type(label.text, into: id, speed: speed)
        case .stroke(let id, let stroke):
            let seconds = Self.seconds(toDraw: stroke.path) / speed
            strokeCount += 1
            let drawn = DrawnStroke(id: strokeCount, stroke: stroke, seconds: seconds)
            if let index = index(of: id), case .strokes(let strokes) = items[index].content {
                items[index].content = .strokes(strokes + [drawn])
            } else {
                remove(id)
                items.append(Item(id: id, content: .strokes([drawn])))
            }
            try await Task.sleep(for: .seconds(seconds))
        case .box(let id, let names, let ink, let fill):
            let around = items.filter { names.contains($0.id) && $0.id != id }
            guard !around.isEmpty else { throw CuvantError("None of these drawings exist: \(names.joined(separator: ", ")).") }
            let area = around.reduce(CGRect.null) { $0.union(Self.bounds(of: $1)) }
                .insetBy(dx: -Self.boxPadding.width, dy: -Self.boxPadding.height)
            let path = Path(roundedRect: area, cornerRadius: Self.boxRadius)
            let stroke = SketchStroke(path: path, ink: ink, fill: fill, width: SketchStroke.defaultWidth)
            remove(id)
            strokeCount += 1
            let drawn = DrawnStroke(id: strokeCount, stroke: stroke, seconds: Self.strokeSeconds.upperBound / speed)
            // Behind everything it holds.
            items.insert(Item(id: id, content: .strokes([drawn])), at: items.firstIndex { names.contains($0.id) } ?? 0)
            try await Task.sleep(for: .seconds(drawn.seconds))
        case .change(let id, let change):
            guard let index = index(of: id) else { throw CuvantError("There is no drawing called \(id).") }
            items[index].isSelected = true
            defer { if let index = self.index(of: id) { items[index].isSelected = false } }
            try await Task.sleep(for: Self.selectionPause)
            withAnimation(.smooth(duration: 0.3)) { apply(change, to: id) }
            if let text = change.text { try await type(text, into: id, speed: speed) }
            try await Task.sleep(for: Self.selectionPause)
        case .erase(let id):
            withAnimation(.easeOut(duration: 0.15)) {
                if let id { remove(id) } else { clear() }
            }
        }
    }

    private func type(_ text: String, into id: String, speed: Double) async throws {
        // Two characters at a time keeps up with fast writing on a 60 Hz display.
        let characters = Array(text)
        setText("", of: id, isWriting: true)
        // Interrupted writing is completed, so no half words stay behind.
        defer { setText(text, of: id, isWriting: false) }
        for end in stride(from: 2, to: characters.count, by: 2) {
            setText(String(characters[..<end]), of: id, isWriting: true)
            try await Task.sleep(for: .seconds(2 / Self.charactersPerSecond / speed))
        }
    }

    private func setText(_ text: String, of id: String, isWriting: Bool) {
        guard let index = index(of: id), case .label(var label) = items[index].content else { return }
        label.text = text
        items[index].content = .label(label)
        items[index].isWriting = isWriting
    }

    private func apply(_ change: SketchChange, to id: String) {
        guard let index = index(of: id) else { return }
        switch items[index].content {
        case .label(var label):
            label.position = change.position ?? label.position
            label.size *= change.scale ?? 1
            label.ink = change.ink ?? label.ink
            label.paper = change.removesPaper ? nil : change.paper ?? label.paper
            items[index].content = .label(label)
        case .strokes(var strokes):
            let corner = Self.bounds(of: strokes).origin
            if let position = change.position {
                items[index].offset = CGSize(width: position.x - corner.x, height: position.y - corner.y)
            }
            items[index].scale *= change.scale ?? 1
            if let ink = change.ink {
                for index in strokes.indices where strokes[index].stroke.ink != nil { strokes[index].stroke.ink = ink }
                items[index].content = .strokes(strokes)
            }
        }
    }

    private static func bounds(of item: Item) -> CGRect {
        switch item.content {
        case .label(let label): return label.bounds
        case .strokes(let strokes):
            let box = bounds(of: strokes)
            return CGRect(x: box.minX + item.offset.width, y: box.minY + item.offset.height,
                          width: box.width * item.scale, height: box.height * item.scale)
        }
    }

    static func bounds(of strokes: [DrawnStroke]) -> CGRect {
        strokes.map(\.stroke.path.boundingRect).reduce(.null) { $0.union($1) }
    }

    private static func seconds(toDraw path: Path) -> Double {
        let box = path.boundingRect
        return min(max((box.width + box.height) * 1.5 / pointsPerSecond, strokeSeconds.lowerBound), strokeSeconds.upperBound)
    }

    private func index(of id: String) -> Int? { items.firstIndex { $0.id == id } }
    private func remove(_ id: String) { items.removeAll { $0.id == id } }
}

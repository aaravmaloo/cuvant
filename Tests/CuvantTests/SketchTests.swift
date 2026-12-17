import CoreGraphics
import Foundation
import SwiftUI
import Testing
@testable import Cuvant

struct SketchTests {
    private func box(_ path: String) throws -> CGRect { try SVGPath.parse(path).boundingRect }

    private func expect(_ path: String, fills expected: CGRect) throws {
        let box = try box(path)
        for (value, wanted) in [(box.minX, expected.minX), (box.minY, expected.minY),
                                (box.maxX, expected.maxX), (box.maxY, expected.maxY)] {
            #expect(abs(value - wanted) < 0.5, "\(path): \(box)")
        }
    }

    /// Every command of the brain's instruction must work as written there.
    @Test func examplesInTheInstructionAreValid() throws {
        let commands = try projectFile("Config/brain-instruction.md").split(separator: "\n")
            .filter { $0.hasPrefix("{") }.flatMap { $0.components(separatedBy: " or ") }
        #expect(commands.count == 8)
        for command in commands { #expect(throws: Never.self) { try SketchCommand(line: command) } }
    }

    @Test func readsPathsWithEveryCommand() throws {
        try expect("M10 10 L20 10 l0,10 H5 v-15 z", fills: CGRect(x: 5, y: 5, width: 15, height: 15))
        try expect("M0 0 10 0 10 20", fills: CGRect(x: 0, y: 0, width: 10, height: 20))
        try expect("m1.5.5-1 2", fills: CGRect(x: 0.5, y: 0.5, width: 1, height: 2))
        try expect("M0 0C0 10 10 10 10 0S20-10 20 0", fills: CGRect(x: 0, y: -7.5, width: 20, height: 15))
        try expect("M0 0Q5 10 10 0T20 0", fills: CGRect(x: 0, y: -5, width: 20, height: 10))
        try expect("M1e1 0L20 0", fills: CGRect(x: 10, y: 0, width: 10, height: 0))
    }

    @Test func drawsArcsOnTheRightSide() throws {
        try expect("M0 0 A10 10 0 0 1 20 0", fills: CGRect(x: 0, y: -10, width: 20, height: 10))
        try expect("M0 0 a10 10 0 0020 0", fills: CGRect(x: 0, y: 0, width: 20, height: 10))
        try expect("M0 10 a10 10 0 1 1 20 0 a10 10 0 1 1 -20 0", fills: CGRect(x: 0, y: 0, width: 20, height: 20))
        // Three quarters of a circle around (10, 0), and one that has to grow to reach its end.
        try expect("M10 -10 A10 10 0 1 1 0 0", fills: CGRect(x: 0, y: -10, width: 20, height: 20))
        try expect("M0 0 A1 1 0 0 1 20 0", fills: CGRect(x: 0, y: -10, width: 20, height: 10))
        try expect("M0 0 A20 10 90 0 1 20 0", fills: CGRect(x: 0, y: -20, width: 20, height: 20))
    }

    @Test func rejectsBrokenPathsAndCommands() {
        for path in ["", "L10 10", "M10", "M0 0 X5 5", "M0 0 L10 ten", "M0 0 Z 5"] {
            #expect(throws: CuvantError.self, "\(path)") { try SVGPath.parse(path) }
        }
        for line in [#"{"write":"a","text":"no place"}"#, #"{"stroke":"a"}"#, #"{"circle":"a","around":[9,9,1,1]}"#, "{}", "{oops"] {
            #expect(throws: (any Error).self, "\(line)") { try SketchCommand(line: line) }
        }
    }

    @Test func separatesWordsFromCommandsInAnyPieces() throws {
        let message = "{\"title\":\"Clock\"}\nAll done.\n  {\"erase\":\"all\"}\n```\n{\"erase\":\"a\"}"
        for size in [1, 3, 7, message.count] {
            var reader = MessageReader()
            var commands: [SketchCommand] = []
            var rest = message[...]
            while !rest.isEmpty {
                commands += try reader.read(String(rest.prefix(size))).map { try $0.get() }
                #expect(!reader.words.contains("{"))
                rest = rest.dropFirst(size)
            }
            commands += try reader.finishLine().map { try $0.get() }
            #expect(commands == [.title("Clock"), .erase(id: nil), .erase(id: "a")])
            #expect(reader.words.trimmingCharacters(in: .whitespacesAndNewlines) == "All done.")
        }
    }

    @Test func placesDrawingsWhereTheScreenshotShowsThem() throws {
        let screenshot = Screenshot(jpeg: Data(), pixelSize: CGSize(width: 1920, height: 1080),
                                    displayBounds: CGRect(x: -2560, y: 100, width: 2560, height: 1440))
        guard case .write(_, let label) = try SketchCommand(line: #"{"write":"a","at":[960,540],"text":"t","size":24}"#)
            .placed(on: screenshot) else { throw CuvantError("not text") }
        #expect(label.position == CGPoint(x: -1280, y: 820))
        #expect(label.size == 32)
        guard case .stroke(_, let stroke) = try SketchCommand(line: #"{"stroke":"a","d":"M0 0H192V108","width":3}"#)
            .placed(on: screenshot) else { throw CuvantError("not a stroke") }
        #expect(stroke.path.boundingRect == CGRect(x: -2560, y: 100, width: 256, height: 144))
        #expect(stroke.width == 4)
    }

    @MainActor @Test(arguments: [
        "Done.", "Chrome isn’t installed, so I opened Vivaldi instead.", "First line\nand a second, longer line",
        "Cloudflare opened to a sign-in screen, so I couldn’t see or list your domains. Please sign in, then ask me again.",
    ])
    func textIsAsWideAsItsLongestLine(text: String) throws {
        let label = SketchLabel(text: text, position: .zero, size: 21, ink: try #require(SketchColor("white")), paper: nil)
        let view = NSHostingView(rootView: InkText(text: text, size: 21, ink: .white, paper: nil, isWriting: false))
        #expect(abs(view.fittingSize.width - label.bounds.width) < 4)
    }

    @MainActor @Test func boxesFitAroundTheirItems() async throws {
        let canvas = Canvas()
        for line in [#"{"write":"a","at":[100,100],"text":"a short line"}"#, #"{"write":"b","at":[100,140],"text":"a much longer line of text"}"#,
                     #"{"box":"frame","items":["a","b"],"fill":"white"}"#] {
            try await canvas.perform(SketchCommand(line: line), hurry: 9)
        }
        #expect(canvas.items.map(\.id) == ["frame", "a", "b"])
        guard case .strokes(let strokes) = canvas.items[0].content, case .label(let label) = canvas.items[2].content else {
            throw CuvantError("wrong items")
        }
        let box = Canvas.bounds(of: strokes)
        #expect(abs(box.minX - 74) < 1 && abs(box.minY - 80) < 1)
        #expect(abs(box.maxX - label.bounds.maxX - 26) < 1 && label.bounds.width > 200)
        await #expect(throws: CuvantError.self) {
            try await canvas.perform(.box(id: "x", around: ["missing"], ink: nil, fill: nil), hurry: 0)
        }
    }

    @MainActor @Test func changesAndErasesByName() async throws {
        let canvas = Canvas()
        for line in [#"{"write":"a","at":[0,0],"text":"one","size":20}"#, #"{"stroke":"b","d":"M10 10H30V30"}"#,
                     #"{"stroke":"b","d":"M10 10V30"}"#, #"{"change":"a","scale":2,"color":"red","text":"two"}"#,
                     #"{"change":"b","at":[110,60],"scale":3}"#] {
            try await canvas.perform(SketchCommand(line: line), hurry: 0)
        }
        guard case .label(let label) = canvas.items[0].content, case .strokes(let strokes) = canvas.items[1].content else {
            throw CuvantError("wrong items")
        }
        #expect(label.text == "two" && label.size == 40 && label.ink == SketchColor("red"))
        #expect(strokes.count == 2 && canvas.items[1].offset == CGSize(width: 100, height: 50) && canvas.items[1].scale == 3)
        #expect(canvas.items.allSatisfy { !$0.isSelected && !$0.isWriting })
        await #expect(throws: CuvantError.self) { try await canvas.perform(.change(id: "c", .init()), hurry: 0) }
        try await canvas.perform(.erase(id: "a"), hurry: 0)
        #expect(canvas.items.map(\.id) == ["b"])
        try await canvas.perform(.erase(id: nil), hurry: 0)
        #expect(canvas.items.isEmpty)
    }
}

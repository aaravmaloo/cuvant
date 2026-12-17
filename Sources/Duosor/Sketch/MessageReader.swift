import Foundation

/// Splits a message into words for the user and drawing commands while the brain is still writing it.
/// Each command is one line that starts with a brace.
struct MessageReader {
    private(set) var words = ""
    private var line = ""

    /// Returns the commands this piece completed, or why one could not be read.
    mutating func read(_ piece: String) -> [Result<SketchCommand, Error>] {
        var commands: [Result<SketchCommand, Error>] = []
        for character in piece {
            if character.isNewline {
                commands += finishLine()
            } else {
                line.append(character)
                if !isCommand, !line.hasPrefix("`") { words.append(character) }
            }
        }
        return commands
    }

    /// The last line has no line break.
    mutating func finishLine() -> [Result<SketchCommand, Error>] {
        defer { line = "" }
        guard isCommand else {
            if !words.isEmpty, !words.hasSuffix("\n") { words.append("\n") }
            return []
        }
        return [Result { [line] in try SketchCommand(line: line) }]
    }

    private var isCommand: Bool { line.drop(while: \.isWhitespace).first == "{" }
}

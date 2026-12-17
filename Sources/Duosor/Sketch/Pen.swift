import Foundation

/// Draws commands one after another, at the pace of a fast hand, while the brain is still writing the next ones.
@MainActor
final class Pen {
    private let canvas: Canvas
    private var waiting: [SketchCommand] = []
    private var drawing: Task<Void, Never>?
    /// What could not be drawn since the last report to the brain.
    private var problems: [String] = []

    init(canvas: Canvas) { self.canvas = canvas }

    func draw(_ command: SketchCommand) {
        waiting.append(command)
        guard drawing == nil else { return }
        drawing = Task {
            while !waiting.isEmpty, !Task.isCancelled {
                let next = waiting.removeFirst()
                do { try await canvas.perform(next, hurry: waiting.count) } catch is CancellationError {} catch { note(error) }
            }
            if !Task.isCancelled { drawing = nil }
        }
    }

    func note(_ error: Error) { problems.append(error.localizedDescription) }

    /// Waits for the last stroke and returns the problems on the way.
    func finish() async -> [String] {
        await drawing?.value
        defer { problems = [] }
        return problems
    }

    /// Leaves what is already drawn.
    func stop() {
        waiting = []
        drawing?.cancel()
        drawing = nil
    }
}

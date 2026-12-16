import CoreVideo

/// Finds which parts of the screen differ between two screenshots, so the brain does not have to spot it by eye.
enum ScreenChanges {
    private static let cell = 16
    /// A cell counts as changed when this many of its pixels differ by more than `brightnessChange`.
    private static let pixelsPerCell = 4
    private static let brightnessChange = 24
    /// Changes at most this many cells apart are one region, such as the letters of a word.
    private static let reach = 2
    private static let maxRegions = 6

    static func describe(from old: Screenshot, to new: Screenshot) -> String? {
        guard let oldFrame = old.frame, let newFrame = new.frame,
              old.pixelSize == new.pixelSize, old.displayBounds == new.displayBounds else { return nil }
        let areas = regions(from: oldFrame, to: newFrame)
        guard !areas.isEmpty else { return "Nothing on the screen changed since the previous screenshot." }
        let list = areas.map { "x \(Int($0.minX))-\(Int($0.maxX)) y \(Int($0.minY))-\(Int($0.maxY))" }
        return "Changed since the previous screenshot: \(list.joined(separator: "; "))"
    }

    /// The largest changed areas in pixels. Both frames must be bi-planar YCbCr and of the same size.
    static func regions(from old: CVPixelBuffer, to new: CVPixelBuffer) -> [CGRect] {
        let columns = CVPixelBufferGetWidth(new) / cell, rows = CVPixelBufferGetHeight(new) / cell
        var changed = changedCells(from: old, to: new, columns: columns, rows: rows)
        var found: [CGRect] = []
        for start in changed.indices where changed[start] {
            changed[start] = false
            var area = CGRect.null
            var pending = [start]
            while let index = pending.popLast() {
                let column = index % columns, row = index / columns
                area = area.union(CGRect(x: column * cell, y: row * cell, width: cell, height: cell))
                for y in max(0, row - reach)...min(rows - 1, row + reach) {
                    for x in max(0, column - reach)...min(columns - 1, column + reach) where changed[y * columns + x] {
                        changed[y * columns + x] = false
                        pending.append(y * columns + x)
                    }
                }
            }
            found.append(area)
        }
        return Array(found.sorted { $0.width * $0.height > $1.width * $1.height }.prefix(maxRegions))
    }

    private static func changedCells(
        from old: CVPixelBuffer, to new: CVPixelBuffer, columns: Int, rows: Int
    ) -> [Bool] {
        for frame in [old, new] { CVPixelBufferLockBaseAddress(frame, .readOnly) }
        defer { for frame in [old, new] { CVPixelBufferUnlockBaseAddress(frame, .readOnly) } }
        func brightness(_ frame: CVPixelBuffer) -> (UnsafePointer<UInt8>, stride: Int) {
            (UnsafePointer(CVPixelBufferGetBaseAddressOfPlane(frame, 0)!.assumingMemoryBound(to: UInt8.self)),
             CVPixelBufferGetBytesPerRowOfPlane(frame, 0))
        }
        let (before, beforeStride) = brightness(old), (after, afterStride) = brightness(new)
        return (0..<rows * columns).map { index in
            let top = index / columns * cell, left = index % columns * cell
            var count = 0
            for y in top..<top + cell {
                for x in left..<left + cell
                where abs(Int(before[y * beforeStride + x]) - Int(after[y * afterStride + x])) > brightnessChange {
                    count += 1
                }
            }
            return count >= pixelsPerCell
        }
    }
}

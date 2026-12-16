import CoreVideo

/// Average brightness of each cell in a coarse grid, used to tell when the screen has stopped changing.
struct FrameSignature {
    static let columns = 64
    static let rows = 40

    let cells: [UInt8]

    /// Expects a bi-planar YCbCr buffer, whose first plane is brightness.
    init(pixelBuffer: CVPixelBuffer) {
        CVPixelBufferLockBaseAddress(pixelBuffer, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(pixelBuffer, .readOnly) }
        let width = CVPixelBufferGetWidthOfPlane(pixelBuffer, 0)
        let height = CVPixelBufferGetHeightOfPlane(pixelBuffer, 0)
        let stride = CVPixelBufferGetBytesPerRowOfPlane(pixelBuffer, 0)
        let luma = CVPixelBufferGetBaseAddressOfPlane(pixelBuffer, 0)!.assumingMemoryBound(to: UInt8.self)

        cells = (0..<Self.rows * Self.columns).map { index in
            let row = index / Self.columns, column = index % Self.columns
            let ys = row * height / Self.rows..<(row + 1) * height / Self.rows
            let xs = column * width / Self.columns..<(column + 1) * width / Self.columns
            var sum = 0
            for y in ys { for x in xs { sum += Int(luma[y * stride + x]) } }
            return UInt8(sum / max(1, ys.count * xs.count))
        }
    }

    /// Share of the screen that changed, from 0 to 1.
    func changedShare(since other: FrameSignature, threshold: Int) -> Double {
        let changed = zip(cells, other.cells).count { abs(Int($0) - Int($1)) > threshold }
        return Double(changed) / Double(cells.count)
    }
}

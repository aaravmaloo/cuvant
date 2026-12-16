import CoreImage
import ScreenCaptureKit

struct Screenshot {
    let jpeg: Data
    let pixelSize: CGSize
    /// Area of the display it shows, in global points with a top-left origin.
    let displayBounds: CGRect
    /// The uncompressed image, kept to find what changed by the next one.
    var frame: CVPixelBuffer?

    var dataURL: String { "data:image/jpeg;base64,\(jpeg.base64EncodedString())" }

    /// Where a pixel of the screenshot is on the desktop.
    func screenPoint(x: Double, y: Double) throws -> CGPoint {
        guard x >= 0, y >= 0, x < pixelSize.width, y < pixelSize.height else {
            throw OpenDiveError("(\(Int(x)), \(Int(y))) is outside the "
                + "\(Int(pixelSize.width))x\(Int(pixelSize.height)) screenshot.")
        }
        return CGPoint(x: displayBounds.minX + x / pixelSize.width * displayBounds.width,
                       y: displayBounds.minY + y / pixelSize.height * displayBounds.height)
    }

    func screenSize(width: Double, height: Double) -> CGSize {
        CGSize(width: width / pixelSize.width * displayBounds.width,
               height: height / pixelSize.height * displayBounds.height)
    }
}

/// Takes screenshots of the display the user is working on, without OpenDive's own windows.
struct ScreenCapture {
    private static let pollInterval = Duration.milliseconds(80)

    let config: AppConfig
    private let imageContext = CIContext()

    init(config: AppConfig) { self.config = config }

    /// Waits until most of the screen stops changing, then captures it. Spinners and blinking cursors do not count.
    func captureWhenStill(around point: CGPoint?) async throws -> Screenshot {
        let deadline = ContinuousClock.now + .milliseconds(config.maxSettleMilliseconds)
        try await Task.sleep(for: .milliseconds(config.actionSettleMilliseconds))
        let target = try await display(containing: point)
        var frame = try await capture(target)
        var signature = FrameSignature(pixelBuffer: frame)
        while ContinuousClock.now < deadline {
            try await Task.sleep(for: Self.pollInterval)
            frame = try await capture(target)
            let latest = FrameSignature(pixelBuffer: frame)
            defer { signature = latest }
            let moving = latest.changedShare(since: signature, threshold: config.frameCellChangeThreshold)
            if moving <= config.stillChangedShare { break }
        }
        return try encode(frame, bounds: CGDisplayBounds(target.display.displayID))
    }

    func capture(around point: CGPoint?) async throws -> Screenshot {
        let target = try await display(containing: point)
        return try encode(try await capture(target), bounds: CGDisplayBounds(target.display.displayID))
    }

    private typealias Target = (display: SCDisplay, filter: SCContentFilter)

    private func display(containing point: CGPoint?) async throws -> Target {
        let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: false)
        let current = point.flatMap { point in
            content.displays.first { CGDisplayBounds($0.displayID).contains(point) }
        }
        guard let display = current ?? content.displays.first(where: { $0.displayID == CGMainDisplayID() }) else {
            throw OpenDiveError("No display is available for capture.")
        }
        let ownApp = content.applications.filter { $0.processID == getpid() }
        return (display, SCContentFilter(display: display, excludingApplications: ownApp, exceptingWindows: []))
    }

    private func capture(_ target: Target) async throws -> CVPixelBuffer {
        let settings = SCStreamConfiguration()
        let scale = min(1, Double(config.screenshotMaxWidth) / Double(target.display.width))
        settings.width = Int(Double(target.display.width) * scale)
        settings.height = Int(Double(target.display.height) * scale)
        settings.pixelFormat = kCVPixelFormatType_420YpCbCr8BiPlanarFullRange
        // The pointer belongs to the user, so it says nothing about the work.
        settings.showsCursor = false
        let sample = try await SCScreenshotManager.captureSampleBuffer(
            contentFilter: target.filter, configuration: settings)
        guard let image = sample.imageBuffer else { throw OpenDiveError("The screenshot was empty.") }
        return image
    }

    private func encode(_ frame: CVPixelBuffer, bounds: CGRect) throws -> Screenshot {
        let quality = CIImageRepresentationOption(rawValue: kCGImageDestinationLossyCompressionQuality as String)
        guard let jpeg = imageContext.jpegRepresentation(
            of: CIImage(cvPixelBuffer: frame), colorSpace: CGColorSpace(name: CGColorSpace.sRGB)!,
            options: [quality: config.jpegQuality]) else { throw OpenDiveError("The screenshot could not be encoded.") }
        return Screenshot(
            jpeg: jpeg,
            pixelSize: CGSize(width: CVPixelBufferGetWidth(frame), height: CVPixelBufferGetHeight(frame)),
            displayBounds: bounds, frame: frame)
    }
}

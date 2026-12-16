import AVFoundation
import CoreVideo
import Testing
@testable import OpenDive

struct MediaTests {
    private func frame(darkSquare side: Int = 0) throws -> CVPixelBuffer {
        var buffer: CVPixelBuffer?
        CVPixelBufferCreate(nil, 1280, 800, kCVPixelFormatType_420YpCbCr8BiPlanarFullRange, nil, &buffer)
        let frame = try #require(buffer)
        CVPixelBufferLockBaseAddress(frame, [])
        defer { CVPixelBufferUnlockBaseAddress(frame, []) }
        let stride = CVPixelBufferGetBytesPerRowOfPlane(frame, 0)
        let luma = CVPixelBufferGetBaseAddressOfPlane(frame, 0)!
        memset(luma, 240, stride * 800)
        for row in 0..<side { memset(luma + (200 + row) * stride + 400, 40, side) }
        return frame
    }

    @Test func aSpinnerCountsAsStillButANewPageDoesNot() throws {
        let config = try shippedConfig()
        let blank = FrameSignature(pixelBuffer: try frame())
        func share(_ other: CVPixelBuffer) -> Double {
            FrameSignature(pixelBuffer: other).changedShare(since: blank, threshold: config.frameCellChangeThreshold)
        }
        #expect(share(try frame()) == 0)
        let spinner = share(try frame(darkSquare: 48))
        #expect(spinner > 0 && spinner <= config.stillChangedShare)
        #expect(share(try frame(darkSquare: 400)) > config.stillChangedShare)
    }

    @Test func reportsWhereTheScreenChanged() throws {
        #expect(ScreenChanges.regions(from: try frame(), to: try frame()).isEmpty)
        #expect(ScreenChanges.regions(from: try frame(), to: try frame(darkSquare: 48))
            == [CGRect(x: 400, y: 192, width: 48, height: 64)])
    }

    @Test func convertsMultichannelMicrophoneTo16kMono() throws {
        let source = try #require(AVAudioFormat(
            commonFormat: .pcmFormatFloat32, sampleRate: 48_000, channels: 2, interleaved: false))
        let target = try #require(AVAudioFormat(
            commonFormat: .pcmFormatInt16, sampleRate: 16_000, channels: 1, interleaved: true))
        let converter = try #require(MicrophoneConverter(from: source, to: target))
        let blocks = 100
        var pcm = Data()
        for block in 0..<blocks {
            let buffer = try #require(AVAudioPCMBuffer(pcmFormat: source, frameCapacity: 4800))
            buffer.frameLength = 4800
            for i in 0..<4800 {
                buffer.floatChannelData![0][i] = 0.5 * sin(2 * .pi * 440 * Float(block * 4800 + i) / 48_000)
                buffer.floatChannelData![1][i] = 1
            }
            pcm += try #require(converter.convert(buffer))
        }
        let samples = pcm.withUnsafeBytes { Array($0.bindMemory(to: Int16.self)) }
        print("missing samples:", blocks * 1600 - samples.count)
        // The resampler holds back a few milliseconds once. Anything that grows would be lost audio.
        #expect((0..<320).contains(blocks * 1600 - samples.count))
        let crossings = zip(samples, samples.dropFirst()).filter { $0 < 0 && $1 >= 0 }.count
        #expect(abs(crossings - 4400) <= 8)
        #expect(abs(Int(samples.max()!) - 16_384) < 400)
    }
}

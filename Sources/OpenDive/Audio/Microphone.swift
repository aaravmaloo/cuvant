import AVFoundation

/// Streams the microphone as 16 kHz PCM16.
final class Microphone {
    private static let format = AVAudioFormat(
        commonFormat: .pcmFormatInt16, sampleRate: 16_000, channels: 1, interleaved: true)!
    private static let tapSeconds = 0.1

    private let engine = AVAudioEngine()
    private let onAudio: (Data) -> Void
    private var configurationObserver: NSObjectProtocol?

    init(onAudio: @escaping (Data) -> Void) { self.onAudio = onAudio }

    func start() throws {
        try startEngine()
        // Plugging in headphones stops the engine and can change the microphone format.
        configurationObserver = NotificationCenter.default.addObserver(
            forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main
        ) { [weak self] _ in try? self?.startEngine() }
    }

    func stop() {
        configurationObserver.map(NotificationCenter.default.removeObserver)
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
    }

    private func startEngine() throws {
        let input = engine.inputNode
        input.removeTap(onBus: 0)
        let source = input.outputFormat(forBus: 0)
        guard source.sampleRate > 0, let converter = MicrophoneConverter(from: source, to: Self.format) else {
            throw OpenDiveError("No usable microphone was found.")
        }
        let frames = AVAudioFrameCount(source.sampleRate * Self.tapSeconds)
        input.installTap(onBus: 0, bufferSize: frames, format: source) { [onAudio] buffer, _ in
            if let data = converter.convert(buffer) { onAudio(data) }
        }
        engine.prepare()
        try engine.start()
    }
}

/// Converts to the format Gemini expects. Uses the first channel of microphones that have several.
final class MicrophoneConverter {
    private let mono: AVAudioFormat
    private let target: AVAudioFormat
    private let converter: AVAudioConverter

    init?(from source: AVAudioFormat, to target: AVAudioFormat) {
        guard let mono = AVAudioFormat(standardFormatWithSampleRate: source.sampleRate, channels: 1),
              let converter = AVAudioConverter(from: mono, to: target) else { return nil }
        self.mono = mono
        self.target = target
        self.converter = converter
    }

    func convert(_ buffer: AVAudioPCMBuffer) -> Data? {
        let ratio = target.sampleRate / mono.sampleRate
        let capacity = AVAudioFrameCount(Double(buffer.frameLength) * ratio) + 32
        guard let channels = buffer.floatChannelData,
              let input = AVAudioPCMBuffer(pcmFormat: mono, frameCapacity: buffer.frameLength),
              let output = AVAudioPCMBuffer(pcmFormat: target, frameCapacity: capacity) else { return nil }
        input.frameLength = buffer.frameLength
        let step = buffer.stride
        for frame in 0..<Int(buffer.frameLength) { input.floatChannelData![0][frame] = channels[0][frame * step] }

        var supplied = false
        converter.convert(to: output, error: nil) { _, status in
            status.pointee = supplied ? .noDataNow : .haveData
            defer { supplied = true }
            return supplied ? nil : input
        }
        guard output.frameLength > 0 else { return nil }
        return Data(bytes: output.int16ChannelData![0], count: Int(output.frameLength) * MemoryLayout<Int16>.size)
    }
}

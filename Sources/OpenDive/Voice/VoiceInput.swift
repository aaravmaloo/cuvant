import Foundation

/// The microphone connected to Gemini, which turns speech into requests for the agent.
@MainActor
final class VoiceInput {
    enum Event {
        /// What the user is saying, as heard so far.
        case heard(String)
        case request(String, ToolCall)
        case stopRequested
        /// Gemini answered by itself, such as small talk.
        case answered(String)
        case closed(String)
    }

    private let client: GeminiLiveClient
    private let microphone: Microphone
    private let onEvent: (Event) -> Void
    private var events: Task<Void, Never>?
    private var heard = ""
    private var answer = ""
    private var handedOver = false

    init(apiKey: String, onEvent: @escaping (Event) -> Void) {
        let client = GeminiLiveClient(apiKey: apiKey)
        self.client = client
        self.onEvent = onEvent
        microphone = Microphone { client.send(LiveProtocol.audio($0)) }
    }

    func start(config: AppConfig, instruction: String) async throws {
        try await client.connect(setup: LiveProtocol.setup(config: config, systemInstruction: instruction))
        try Task.checkCancellation()
        try microphone.start()
        events = Task { for await event in client.events { receive(event) } }
    }

    func stop() {
        events?.cancel()
        microphone.stop()
        client.close()
    }

    func report(_ result: String, for call: ToolCall) {
        client.send(LiveProtocol.toolResponse(to: call, result: result))
    }

    private func receive(_ event: LiveEvent) {
        switch event {
        case .userTranscript(let text):
            heard += text
            onEvent(.heard(heard))
        case .modelTranscript(let text): answer += text
        case .toolCalls(let calls):
            for call in calls {
                handedOver = true
                switch call.name {
                case VoiceTools.useComputer: onEvent(.request(call.arguments["request"] as? String ?? heard, call))
                case VoiceTools.stopComputer:
                    onEvent(.stopRequested)
                    report("stopped", for: call)
                default: report("unknown tool", for: call)
                }
            }
        case .turnComplete, .interrupted:
            if !handedOver, !answer.isEmpty { onEvent(.answered(answer)) }
            (heard, answer, handedOver) = ("", "", false)
        case .closed(let reason): onEvent(.closed(reason))
        case .setupComplete: break
        }
    }
}

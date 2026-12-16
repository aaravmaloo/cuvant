import Foundation

struct ToolCall: Equatable {
    let id: String
    let name: String
    let arguments: [String: AnyHashable]
}

enum LiveEvent: Equatable {
    case setupComplete
    case userTranscript(String)
    case modelTranscript(String)
    case toolCalls([ToolCall])
    case interrupted
    case turnComplete
    case closed(String)
}

/// Message shapes of Gemini's BidiGenerateContent WebSocket.
enum LiveProtocol {
    static let endpoint = URL(string: "wss://generativelanguage.googleapis.com/ws/"
        + "google.ai.generativelanguage.v1beta.GenerativeService.BidiGenerateContent")!

    static func setup(config: AppConfig, systemInstruction: String) -> [String: Any] {
        ["setup": [
            "model": "models/\(config.voiceModel)",
            // The model cannot reply in text. Its audio is never played, only the transcript is shown.
            "generationConfig": ["responseModalities": ["AUDIO"]],
            "systemInstruction": ["parts": [["text": systemInstruction]]],
            "tools": [["functionDeclarations": VoiceTools.declarations]],
            "contextWindowCompression": [
                "triggerTokens": String(config.contextTriggerTokens),
                "slidingWindow": ["targetTokens": String(config.contextTargetTokens)],
            ],
            "inputAudioTranscription": [String: Any](),
            "outputAudioTranscription": [String: Any](),
        ] as [String: Any]]
    }

    static func audio(_ pcm: Data) -> [String: Any] {
        ["realtimeInput": ["audio": ["data": pcm.base64EncodedString(), "mimeType": "audio/pcm;rate=16000"]]]
    }

    static func text(_ text: String) -> [String: Any] { ["realtimeInput": ["text": text]] }

    static func toolResponse(to call: ToolCall, result: String) -> [String: Any] {
        ["toolResponse": ["functionResponses": [
            // The user has already read the result, so the model only takes note of it.
            ["id": call.id, "name": call.name, "response": ["result": result], "scheduling": "SILENT"] as [String: Any],
        ]]]
    }

    /// One server message can carry several events, such as audio together with a transcript.
    static func events(from data: Data) -> [LiveEvent] {
        guard let message = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return [] }
        var events: [LiveEvent] = []
        if message["setupComplete"] != nil { events.append(.setupComplete) }
        if let content = message["serverContent"] as? [String: Any] {
            if content["interrupted"] as? Bool == true { events.append(.interrupted) }
            if let text = transcript(content["inputTranscription"]) { events.append(.userTranscript(text)) }
            if let text = transcript(content["outputTranscription"]) { events.append(.modelTranscript(text)) }
            if content["turnComplete"] as? Bool == true { events.append(.turnComplete) }
        }
        if let calls = (message["toolCall"] as? [String: Any])?["functionCalls"] as? [[String: Any]] {
            events.append(.toolCalls(calls.compactMap(toolCall)))
        }
        return events
    }

    private static func transcript(_ value: Any?) -> String? {
        guard let text = (value as? [String: Any])?["text"] as? String, !text.isEmpty else { return nil }
        return text
    }

    private static func toolCall(_ value: [String: Any]) -> ToolCall? {
        guard let id = value["id"] as? String, let name = value["name"] as? String else { return nil }
        return ToolCall(id: id, name: name, arguments: value["args"] as? [String: AnyHashable] ?? [:])
    }
}

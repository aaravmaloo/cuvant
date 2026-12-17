import Foundation

/// Asks Gemini how serious a step is. The word list only picks the steps worth asking about, because words alone
/// cannot tell opening a reply from sending one.
struct ApprovalJudge {
    /// What Gemini sees. The label and typed text come from the screen, not from the brain.
    struct Step: Encodable {
        let request: String
        let app: String
        let step: String
        let label: String
        let purpose: String
        let typed: String
    }

    private struct Verdict: Decodable {
        let severity: Severity
        let isRequested: Bool

        /// What the user plainly asked for needs no second yes, unless it cannot be undone.
        var needed: Severity { isRequested && severity != .high ? .none : severity }
    }
    private struct Response: Decodable {
        struct Candidate: Decodable { let content: Content }
        struct Content: Decodable { let parts: [Part] }
        struct Part: Decodable { let text: String? }
        let candidates: [Candidate]
    }

    private static let models = URL(string: "https://generativelanguage.googleapis.com/v1beta/models")!

    let apiKey: String
    let instruction: String
    let config: AppConfig

    func severity(of step: Step) async throws -> Severity {
        let text = String(decoding: try JSONEncoder().encode(step), as: UTF8.self)
        let verdict: [String: Any] = [
            "type": "OBJECT", "required": ["effect", "severity", "isRequested"],
            // Saying what the step does first makes the rating fit the step rather than its stated purpose.
            "propertyOrdering": ["effect", "severity", "isRequested"],
            "properties": [
                "effect": ["type": "STRING"],
                "severity": ["type": "STRING", "enum": Severity.allCases.map(\.rawValue)],
                "isRequested": ["type": "BOOLEAN"],
            ],
        ]
        var request = URLRequest(url: Self.models.appending(path: "\(config.approvalModel):generateContent"),
                                 timeoutInterval: config.approvalTimeoutSeconds)
        request.httpMethod = "POST"
        request.setValue(apiKey, forHTTPHeaderField: "x-goog-api-key")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: [
            "systemInstruction": ["parts": [["text": instruction]]],
            "contents": [["role": "user", "parts": [["text": text]]]],
            "generationConfig": [
                "responseMimeType": "application/json", "responseSchema": verdict,
                "thinkingConfig": ["thinkingLevel": "minimal"],
            ],
        ])
        let (data, response) = try await URLSession.shared.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard status == 200 else { throw CuvantError("Gemini answered with status \(status).") }
        let answer = try JSONDecoder().decode(Response.self, from: data).candidates.first?.content.parts
            .compactMap(\.text).joined() ?? ""
        return try JSONDecoder().decode(Verdict.self, from: Data(answer.utf8)).needed
    }
}

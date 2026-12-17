import Foundation

/// The user's Gemini key, kept in the Keychain.
enum GeminiKey {
    private static let item = KeychainItem(service: "Cuvant", account: "Gemini API key")
    private static let models = URL(string: "https://generativelanguage.googleapis.com/v1beta/models?pageSize=1")!

    static func saved() throws -> String? { try item.read() }
    static func save(_ key: String) throws { try item.write(key) }

    /// Asks Google whether the key works. Listing the models is free.
    static func isValid(_ key: String) async throws -> Bool {
        var request = URLRequest(url: models, timeoutInterval: 10)
        request.setValue(key, forHTTPHeaderField: "x-goog-api-key")
        let (_, response) = try await URLSession.shared.data(for: request)
        switch (response as? HTTPURLResponse)?.statusCode ?? 0 {
        case 200: return true
        case 400, 401, 403: return false
        case let status: throw CuvantError("Google answered with status \(status).")
        }
    }
}

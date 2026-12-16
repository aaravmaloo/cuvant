import Foundation

struct AppConfig: Decodable {
    let brainModel: String
    let brainEffort: String
    let brainServiceTier: String
    let voiceModel: String
    let contextTriggerTokens: Int
    let contextTargetTokens: Int
    let idleTimeoutSeconds: Double

    let screenshotMaxWidth: Int
    let jpegQuality: Double
    let frameCellChangeThreshold: Int
    let stillChangedShare: Double
    let actionSettleMilliseconds: Int
    let maxSettleMilliseconds: Int
    let maxAccessibilityElements: Int

    let cursorGlideMilliseconds: Int
    let answerSeconds: Double

    let mouseQuietMilliseconds: Int
    let doubleEscapeSeconds: Double

    let confirmWords: [String]
    let confirmShortcuts: [String]
    let confirmReturnInApps: [String]
}

struct AppEnvironment {
    let config: AppConfig
    let voiceInstruction: String
    let brainInstruction: String
    let codexConfig: URL
    let logDirectory: URL
    let geminiAPIKey: String

    static func load() throws -> AppEnvironment {
        let root = try projectRoot()
        let configDirectory = root.appending(path: "Config")
        let config = try JSONDecoder().decode(
            AppConfig.self, from: Data(contentsOf: configDirectory.appending(path: "config.json")))
        func instruction(_ name: String) throws -> String {
            try String(contentsOf: configDirectory.appending(path: name), encoding: .utf8)
        }
        let dotEnv = (try? String(contentsOf: root.appending(path: ".env"), encoding: .utf8)) ?? ""
        guard let key = parseDotEnv(dotEnv)["GEMINI_API_KEY"], !key.isEmpty else {
            throw OpenDiveError("GEMINI_API_KEY is missing from \(root.path)/.env")
        }
        return AppEnvironment(
            config: config, voiceInstruction: try instruction("voice-instruction.md"),
            brainInstruction: try instruction("brain-instruction.md"),
            codexConfig: configDirectory.appending(path: "codex.toml"),
            logDirectory: root.appending(path: "logs"), geminiAPIKey: key)
    }

    func brainInstruction(for catalog: AppCatalog) -> String {
        """
        \(brainInstruction)
        This Mac
        - Default browser: \(AppCatalog.defaultBrowser)
        - Installed apps: \(catalog.listedNames.joined(separator: ", "))
        """
    }

    static func parseDotEnv(_ text: String) -> [String: String] {
        var values: [String: String] = [:]
        for line in text.split(whereSeparator: \.isNewline) {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            guard !trimmed.hasPrefix("#"), let equals = trimmed.firstIndex(of: "=") else { continue }
            let name = trimmed[..<equals].trimmingCharacters(in: .whitespaces)
            values[name] = trimmed[trimmed.index(after: equals)...]
                .trimmingCharacters(in: CharacterSet(charactersIn: " \"'"))
        }
        return values
    }

    /// The app runs from inside the project folder, so config and .env are found by walking up.
    private static func projectRoot() throws -> URL {
        let starts = [Bundle.main.bundleURL, URL(filePath: FileManager.default.currentDirectoryPath)]
        for start in starts {
            var directory = start.standardizedFileURL
            while directory.path != "/" {
                if FileManager.default.fileExists(atPath: directory.appending(path: "Config/config.json").path) {
                    return directory
                }
                directory.deleteLastPathComponent()
            }
        }
        throw OpenDiveError("Config/config.json not found. Keep OpenDive.app inside its project folder.")
    }
}

struct OpenDiveError: LocalizedError {
    let errorDescription: String?
    init(_ message: String) { errorDescription = message }
}

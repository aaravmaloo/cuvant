import Foundation

struct AppConfig: Decodable {
    let brainModel: String
    let brainEffort: Effort
    let brainServiceTier: String
    let voiceModel: String
    let approvalModel: String
    let approvalTimeoutSeconds: Double
    let contextTriggerTokens: Int
    let contextTargetTokens: Int
    let idleTimeoutSeconds: Double

    let screenshotMaxWidth: Int
    let jpegQuality: Double
    let frameCellChangeThreshold: Int
    let stillChangedShare: Double
    let actionSettleMilliseconds: Int
    let maxSettleMilliseconds: Int
    let pageLoadSeconds: Double
    let maxAccessibilityElements: Int

    let cursorGlideMilliseconds: Int
    let answerSeconds: Double

    let mouseQuietMilliseconds: Int
    let doubleEscapeSeconds: Double

    let holdSeconds: HoldSeconds
    let confirmWords: [String]
    let confirmShortcuts: [String]
    let confirmReturnInApps: [String]

    /// How long the user holds Tab to allow a step.
    struct HoldSeconds: Decodable {
        let low, medium, high: Double

        subscript(severity: Severity) -> Double {
            switch severity {
            case .none, .low: low
            case .medium: medium
            case .high: high
            }
        }
    }

    /// How hard the brain thinks at each speed.
    struct Effort: Decodable {
        let fast, slow: String

        subscript(speed: Speed) -> String { speed == .fast ? fast : slow }
    }
}

struct AppEnvironment {
    let config: AppConfig
    let voiceInstruction: String
    let brainInstruction: String
    let approvalInstruction: String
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
            throw DuosorError("GEMINI_API_KEY is missing from \(root.path)/.env")
        }
        return AppEnvironment(
            config: config, voiceInstruction: try instruction("voice-instruction.md"),
            brainInstruction: try instruction("brain-instruction.md"),
            approvalInstruction: try instruction("approval-instruction.md"),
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
        throw DuosorError("Config/config.json not found. Keep Duosor.app inside its project folder.")
    }
}

struct DuosorError: LocalizedError {
    let errorDescription: String?
    init(_ message: String) { errorDescription = message }
}

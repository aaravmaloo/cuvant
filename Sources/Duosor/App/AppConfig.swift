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

extension AppConfig {
    /// The settings inside the app, or the ones in the project folder when there is no app around the program.
    static let directory: URL = {
        let bundled = Bundle.main.bundleURL.appending(path: "Contents/Resources/Config")
        return FileManager.default.fileExists(atPath: bundled.path) ? bundled : URL(filePath: "Config")
    }()

    static let codexConfig = directory.appending(path: "codex.toml")

    static func load() throws -> AppConfig {
        try JSONDecoder().decode(AppConfig.self, from: Data(contentsOf: directory.appending(path: "config.json")))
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
        func instruction(_ name: String) throws -> String {
            try String(contentsOf: AppConfig.directory.appending(path: name), encoding: .utf8)
        }
        guard let key = try GeminiKey.saved() else { throw DuosorError("Add your Gemini key first: Set Up Duosor… in the menu.") }
        return AppEnvironment(
            config: try .load(), voiceInstruction: try instruction("voice-instruction.md"),
            brainInstruction: try instruction("brain-instruction.md"),
            approvalInstruction: try instruction("approval-instruction.md"),
            codexConfig: AppConfig.codexConfig,
            logDirectory: .libraryDirectory.appending(path: "Logs/Duosor"), geminiAPIKey: key)
    }

    func brainInstruction(for catalog: AppCatalog) -> String {
        """
        \(brainInstruction)
        This Mac
        - Default browser: \(AppCatalog.defaultBrowser)
        - Installed apps: \(catalog.listedNames.joined(separator: ", "))
        """
    }
}

struct DuosorError: LocalizedError {
    let errorDescription: String?
    init(_ message: String) { errorDescription = message }
}

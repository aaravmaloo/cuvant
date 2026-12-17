import Foundation
import Testing
@testable import Cuvant

let projectRoot = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
    .deletingLastPathComponent()

func shippedConfig() throws -> AppConfig {
    try JSONDecoder().decode(AppConfig.self, from: Data(contentsOf: projectRoot.appending(path: "Config/config.json")))
}

func projectFile(_ path: String) throws -> String {
    try String(contentsOf: projectRoot.appending(path: path), encoding: .utf8)
}

/// The live tests read their key from `.env`. The app itself only uses the Keychain.
func geminiTestKey() throws -> String {
    let line = try projectFile(".env").split(separator: "\n").first { $0.hasPrefix("GEMINI_API_KEY=") }
    return try #require(line).dropFirst("GEMINI_API_KEY=".count).trimmingCharacters(in: CharacterSet(charactersIn: "\" "))
}

/// Parses an action the way it arrives from the brain, against a 1920x1080 screenshot of a 2560x1440 display.
func action(_ json: String, display: CGRect = CGRect(x: 0, y: 0, width: 2560, height: 1440)) throws -> DesktopAction {
    let values = try JSONSerialization.jsonObject(with: Data(json.utf8)) as! [String: Any]
    let screenshot = Screenshot(jpeg: Data(), pixelSize: CGSize(width: 1920, height: 1080), displayBounds: display)
    return try DesktopAction(.init(values: values), screenshot: screenshot)
}

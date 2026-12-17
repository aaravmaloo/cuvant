import Foundation

/// A separate Codex profile for Duosor, so personal rules and plugins stay out of the brain.
/// It borrows the login of the user's own Codex, unless they signed in through Duosor.
enum CodexHome {
    private static let directory = URL.applicationSupportDirectory.appending(path: "Duosor/codex")
    private static let login = directory.appending(path: "auth.json")
    private static let sharedLogin = URL.homeDirectory.appending(path: ".codex/auth.json")

    static var isSignedIn: Bool { hasOwnLogin || FileManager.default.fileExists(atPath: sharedLogin.path) }

    private static var hasOwnLogin: Bool {
        (try? FileManager.default.attributesOfItem(atPath: login.path)[.type] as? FileAttributeType) == .typeRegular
    }

    /// With `newLogin`, the next sign-in is saved here and leaves the user's own Codex alone.
    static func prepare(codexConfig: URL, newLogin: Bool = false) throws -> URL {
        let files = FileManager.default
        try files.createDirectory(at: directory, withIntermediateDirectories: true)
        if !hasOwnLogin {
            try? files.removeItem(at: login)
            if !newLogin, files.fileExists(atPath: sharedLogin.path) {
                try files.createSymbolicLink(at: login, withDestinationURL: sharedLogin)
            }
        }
        try Data(contentsOf: codexConfig).write(to: directory.appending(path: "config.toml"))
        return directory
    }
}

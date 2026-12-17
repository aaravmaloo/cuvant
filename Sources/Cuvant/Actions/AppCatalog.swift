import AppKit

/// Installed apps, so the brain knows what exists and a wrong name never opens something unrelated.
struct AppCatalog {
    private static let folders = ["/Applications", "/System/Applications", "/System/Library/CoreServices"]

    let apps: [String: URL]

    static func installed() -> AppCatalog {
        let userFolder = FileManager.default.homeDirectoryForCurrentUser.appending(path: "Applications")
        let folders = [userFolder] + Self.folders.map { URL(filePath: $0) }
        var apps: [String: URL] = [:]
        for folder in folders {
            let entries = contents(of: folder)
            // Some apps, such as DaVinci Resolve, sit one folder down.
            let nested = folder.lastPathComponent == "CoreServices" ? []
                : entries.filter { $0.pathExtension.isEmpty }.flatMap(contents)
            for app in entries + nested where app.pathExtension == "app" {
                apps[app.deletingPathExtension().lastPathComponent] = app
            }
        }
        return AppCatalog(apps: apps)
    }

    /// Names worth telling the brain about. CoreServices holds Finder and dozens of background helpers.
    var listedNames: [String] {
        apps.filter { !$0.value.path.contains("CoreServices") || $0.key == "Finder" }.keys.sorted()
    }

    static var defaultBrowser: String {
        NSWorkspace.shared.urlForApplication(toOpen: URL(string: "https://example.com")!)?
            .deletingPathExtension().lastPathComponent ?? "Safari"
    }

    static func isBrowser(_ app: NSRunningApplication) -> Bool {
        NSWorkspace.shared.urlsForApplications(toOpen: URL(string: "https://example.com")!)
            .contains { $0.standardizedFileURL == app.bundleURL?.standardizedFileURL }
    }

    func find(_ name: String) throws -> URL {
        let wanted = Self.normalize(name)
        if let exact = apps.first(where: { Self.normalize($0.key) == wanted }) { return exact.value }
        let similar = wanted.isEmpty ? [:] : apps.filter { Self.normalize($0.key).contains(wanted) }
        if similar.count == 1 { return similar.first!.value }
        throw CuvantError(similar.isEmpty
            ? "\(name) is not installed. The default browser is \(Self.defaultBrowser)."
            : "\(name) could be any of: \(similar.keys.sorted().joined(separator: ", ")).")
    }

    private static func normalize(_ name: String) -> String {
        let name = name.lowercased()
        return (name.hasSuffix(".app") ? String(name.dropLast(4)) : name).filter { $0.isLetter || $0.isNumber }
    }

    private static func contents(of folder: URL) -> [URL] {
        (try? FileManager.default.contentsOfDirectory(
            at: folder, includingPropertiesForKeys: nil, options: .skipsHiddenFiles)) ?? []
    }
}

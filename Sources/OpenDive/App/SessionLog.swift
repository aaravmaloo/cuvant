import Foundation

/// A local record of what was heard, decided and done, for finding out why something went wrong.
struct SessionLog {
    private let handle: FileHandle

    init(directory: URL) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let file = directory.appending(path: "\(Date.now.formatted(.iso8601.year().month().day())).log")
        if !FileManager.default.fileExists(atPath: file.path) {
            FileManager.default.createFile(atPath: file.path, contents: nil, attributes: [.posixPermissions: 0o600])
        }
        handle = try FileHandle(forWritingTo: file)
        try handle.seekToEnd()
    }

    func write(_ text: String) {
        let time = Date.now.formatted(.dateTime.hour().minute().second())
        try? handle.write(contentsOf: Data("\(time) \(text)\n".utf8))
    }
}

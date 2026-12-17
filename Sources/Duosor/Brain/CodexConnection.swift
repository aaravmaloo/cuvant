import AppKit

/// JSON-RPC over stdio to a local `codex app-server`, which is signed in with the user's ChatGPT plan.
@MainActor
final class CodexConnection {
    typealias Message = [String: Any]

    /// Server requests and notifications. Responses go to the caller of `request`.
    var onMessage: (Message) -> Void = { _ in }
    var onExit: () -> Void = {}

    private let process = Process()
    private let input = Pipe()
    private let output = Pipe()
    private var pending: [Int: CheckedContinuation<Message, Error>] = [:]
    private var nextID = 0
    private var reader: Task<Void, Never>?

    /// Sent as a notification when there is no codex on this Mac.
    static let missing = "duosor/codexMissing"

    func start(home: URL) async throws {
        // A login shell finds codex and node wherever the user installed them. The ChatGPT app brings its own copy.
        let script = """
            codex=$(whence -p codex) || codex=$0
            [[ -x $codex ]] || { echo '{"method":"\(Self.missing)"}'; exit 1 }
            exec $codex app-server
            """
        let chatGPT = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.openai.codex")
        process.executableURL = URL(filePath: "/bin/zsh")
        process.arguments = ["-lic", script, chatGPT?.appending(path: "Contents/Resources/codex-cli/bin/codex").path ?? ""]
        process.environment = ProcessInfo.processInfo.environment.merging(["CODEX_HOME": home.path]) { $1 }
        process.currentDirectoryURL = home
        process.standardInput = input
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        try process.run()

        let lines = output.fileHandleForReading.bytes.lines
        reader = Task { [weak self] in
            do { for try await line in lines { self?.receive(line) } } catch {}
            self?.exited()
        }
        _ = try await request("initialize", [
            "clientInfo": ["name": "duosor", "version": "0.2"],
            "capabilities": ["experimentalApi": true],  // needed for dynamicTools
        ])
        notify("initialized")
    }

    func stop() {
        onExit = {}
        reader?.cancel()
        if process.isRunning { process.terminate() }
        exited()
    }

    func request(_ method: String, _ parameters: Message) async throws -> Message {
        guard process.isRunning else { throw Self.exitError }
        nextID += 1
        let id = nextID
        return try await withCheckedThrowingContinuation { continuation in
            pending[id] = continuation
            send(["id": id, "method": method, "params": parameters])
        }
    }

    func notify(_ method: String) { send(["method": method]) }
    func respond(to id: Any, result: Message) { send(["id": id, "result": result]) }
    func reject(_ id: Any) { send(["id": id, "error": ["code": -32601, "message": "Not supported by Duosor"]]) }

    private static let exitError = DuosorError(
        "Codex stopped running. Choose Set Up Duosor… in the menu to check your ChatGPT sign-in.")

    private func send(_ message: Message) {
        guard var data = try? JSONSerialization.data(withJSONObject: message) else { return }
        data.append(UInt8(ascii: "\n"))
        try? input.fileHandleForWriting.write(contentsOf: data)
    }

    private func receive(_ line: String) {
        // Shell startup files may print to stdout before codex starts.
        guard let message = try? JSONSerialization.jsonObject(with: Data(line.utf8)) as? Message else { return }
        guard message["method"] == nil, let id = message["id"] as? Int else { return onMessage(message) }
        let continuation = pending.removeValue(forKey: id)
        if let error = message["error"] as? Message {
            continuation?.resume(throwing: DuosorError("Codex: \(error["message"] as? String ?? "unknown error")"))
        } else {
            continuation?.resume(returning: message["result"] as? Message ?? [:])
        }
    }

    private func exited() {
        pending.values.forEach { $0.resume(throwing: Self.exitError) }
        pending = [:]
        onExit()
    }
}

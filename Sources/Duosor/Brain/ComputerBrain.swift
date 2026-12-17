import Foundation

struct ActResult {
    let text: String
    let screenshot: Screenshot?
}

/// GPT on the user's ChatGPT plan. Takes a request, looks at the screen, acts through `act`, and reports back.
@MainActor
final class ComputerBrain {
    private let config: AppConfig
    /// The words written so far in the message the brain is writing, and each drawing command in it.
    private let onWords: (String) -> Void
    private let onSketch: (Result<SketchCommand, Error>) -> Void
    private let act: ([DesktopAction.Arguments]) async -> ActResult
    private let connection = CodexConnection()
    private var threadID = ""
    private var turnID: String?
    private var finished: CheckedContinuation<String, Never>?
    private var answer = ""
    private var writing = (messageID: "", reader: MessageReader())
    private var actions: Task<Void, Never>?

    var isWorking: Bool { finished != nil }

    init(config: AppConfig, onWords: @escaping (String) -> Void = { _ in },
         onSketch: @escaping (Result<SketchCommand, Error>) -> Void = { _ in },
         act: @escaping ([DesktopAction.Arguments]) async -> ActResult) {
        self.config = config
        self.onWords = onWords
        self.onSketch = onSketch
        self.act = act
    }

    func start(instruction: String, codexConfig: URL) async throws {
        connection.onMessage = { [weak self] in self?.receive($0) }
        connection.onExit = { [weak self] in self?.finish("failed: the computer agent stopped running") }
        let home = try Self.prepareHome(codexConfig: codexConfig)
        try connection.start(home: home)
        _ = try await connection.request("initialize", [
            "clientInfo": ["name": "duosor", "version": "0.2"],
            "capabilities": ["experimentalApi": true],  // needed for dynamicTools
        ])
        connection.notify("initialized")
        threadID = try await startThread(instruction: instruction, home: home)
        try await warmUp(instruction: instruction, home: home)
    }

    /// The first turn after launch takes about a second longer than later ones, even on another thread.
    /// This one spends that second before the user asks for anything.
    private func warmUp(instruction: String, home: URL) async throws {
        _ = try await connection.request("turn/start", [
            "threadId": try await startThread(instruction: instruction, home: home),
            "effort": "none", "serviceTier": config.brainServiceTier,
            "input": [["type": "text", "text": "Reply with OK."]],
        ])
    }

    private func startThread(instruction: String, home: URL) async throws -> String {
        let response = try await connection.request("thread/start", [
            "model": config.brainModel, "serviceTier": config.brainServiceTier, "ephemeral": true, "cwd": home.path,
            "sandbox": "read-only", "approvalPolicy": "never", "environments": [String](),
            "baseInstructions": instruction, "dynamicTools": [ActTool.specification],
        ])
        guard let id = (response["thread"] as? [String: Any])?["id"] as? String else {
            throw DuosorError("Codex did not start a thread.")
        }
        return id
    }

    /// Works on the request until it is done and returns what to tell the user, if anything.
    func run(_ request: String, speed: Speed = .slow, look: @escaping () async -> ActResult) async -> String {
        answer = ""
        return await withCheckedContinuation { continuation in
            finished = continuation
            Task {
                do {
                    let now = await look()
                    // The user may have stopped it already.
                    guard isWorking else { return }
                    var input: [[String: Any]] = [["type": "text", "text": "User: \(request)\n\nSpeed: \(speed.rawValue)\n\(now.text)"]]
                    if let screenshot = now.screenshot { input.append(["type": "image", "url": screenshot.dataURL]) }
                    let response = try await connection.request("turn/start", [
                        "threadId": threadID, "effort": config.brainEffort[speed], "serviceTier": config.brainServiceTier,
                        "input": input,
                    ])
                    let id = (response["turn"] as? [String: Any])?["id"] as? String
                    if isWorking { turnID = id } else { interruptTurn(id) }
                } catch {
                    finish("failed: \(error.localizedDescription)")
                }
            }
        }
    }

    /// Adds something the user said to the work in progress.
    func steer(_ request: String) async throws {
        guard let turnID else { throw DuosorError("The task is still starting. Try again in a moment.") }
        _ = try await connection.request("turn/steer", [
            "threadId": threadID, "expectedTurnId": turnID,
            "input": [["type": "text", "text": "User, while you work: \(request)"]],
        ])
    }

    func interrupt(reason: String) {
        guard isWorking else { return }
        actions?.cancel()
        interruptTurn(turnID)
        finish(reason)
    }

    func stop() {
        actions?.cancel()
        finish("stopped")
        connection.stop()
    }

    private func interruptTurn(_ id: String?) {
        guard let id else { return }
        Task { try? await connection.request("turn/interrupt", ["threadId": threadID, "turnId": id]) }
    }

    private func finish(_ result: String) {
        turnID = nil
        finished?.resume(returning: result)
        finished = nil
    }

    private func receive(_ message: CodexConnection.Message) {
        let parameters = message["params"] as? [String: Any] ?? [:]
        // The warm-up has its own thread.
        if let thread = parameters["threadId"] as? String, thread != threadID { return }
        let turn = parameters["turn"] as? [String: Any]
        if let id = message["id"] {
            guard message["method"] as? String == "item/tool/call", parameters["tool"] as? String == ActTool.name else {
                return connection.reject(id)
            }
            return runActions(parameters["arguments"] as? [String: Any] ?? [:], respondingTo: id)
        }
        switch message["method"] as? String {
        case "turn/started":
            if isWorking { turnID = turn?["id"] as? String }
        case "item/agentMessage/delta":
            // Text can still arrive from a turn that was just stopped.
            guard isWorking, turnID == nil || parameters["turnId"] as? String == turnID else { return }
            let id = parameters["itemId"] as? String ?? ""
            if id != writing.messageID { writing = (id, MessageReader()) }
            let before = writing.reader.words
            writing.reader.read(parameters["delta"] as? String ?? "").forEach(onSketch)
            if writing.reader.words != before { onWords(writing.reader.words.trimmingCharacters(in: .whitespacesAndNewlines)) }
        case "item/completed":
            guard let item = parameters["item"] as? [String: Any], item["type"] as? String == "agentMessage",
                  isWorking, item["id"] as? String == writing.messageID else { return }
            writing.reader.finishLine().forEach(onSketch)
            answer = writing.reader.words.trimmingCharacters(in: .whitespacesAndNewlines)
        case "turn/completed":
            // An interrupted turn completes late, possibly after the next one has started.
            guard let turnID, turn?["id"] as? String == turnID else { return }
            let error = (turn?["error"] as? [String: Any])?["message"] as? String
            finish(error.map { "failed: \($0)" } ?? answer)
        default: break
        }
    }

    private func runActions(_ arguments: [String: Any], respondingTo id: Any) {
        let calls = (arguments["actions"] as? [[String: Any]] ?? []).map(DesktopAction.Arguments.init)
        actions = Task {
            let result = isWorking ? await act(calls) : ActResult(text: "cancelled", screenshot: nil)
            var content: [[String: Any]] = [["type": "inputText", "text": result.text]]
            if let screenshot = result.screenshot {
                content.append(["type": "inputImage", "imageUrl": screenshot.dataURL])
            }
            connection.respond(to: id, result: ["success": true, "contentItems": content])
        }
    }

    /// A separate Codex profile that shares only the login, so personal rules and plugins stay out of the brain.
    private static func prepareHome(codexConfig: URL) throws -> URL {
        let files = FileManager.default
        let login = files.homeDirectoryForCurrentUser.appending(path: ".codex/auth.json")
        guard files.fileExists(atPath: login.path) else {
            throw DuosorError("Codex is not signed in. Run `codex login` in Terminal and choose ChatGPT.")
        }
        let home = URL.applicationSupportDirectory.appending(path: "Duosor/codex")
        try files.createDirectory(at: home, withIntermediateDirectories: true)
        let link = home.appending(path: "auth.json")
        try? files.removeItem(at: link)
        try files.createSymbolicLink(at: link, withDestinationURL: login)
        try Data(contentsOf: codexConfig).write(to: home.appending(path: "config.toml"))
        return home
    }
}

import AppKit
import Testing
@testable import Duosor

private let enabled = ProcessInfo.processInfo.environment["DUOSOR_LIVE_TESTS"] != nil

/// Talks to Gemini with synthetic speech. Run with DUOSOR_LIVE_TESTS=1.
@Suite(.enabled(if: enabled), .serialized)
struct LiveVoiceTests {
    private func speech(_ text: String) throws -> Data {
        let file = FileManager.default.temporaryDirectory.appending(path: "\(UUID()).wav")
        defer { try? FileManager.default.removeItem(at: file) }
        try Process.run(URL(filePath: "/usr/bin/say"), arguments: [
            "-o", file.path, "--data-format=LEI16@16000", text]).waitUntilExit()
        return try Data(contentsOf: file).dropFirst(44)
    }

    /// Speaks to the model and returns what it hands over, or what it answers by itself.
    private func listen(to spoken: String) async throws -> (requests: [String], answer: String) {
        let key = try #require(AppEnvironment.parseDotEnv(projectFile(".env"))["GEMINI_API_KEY"])
        let client = GeminiLiveClient(apiKey: key)
        try await client.connect(setup: LiveProtocol.setup(
            config: shippedConfig(), systemInstruction: projectFile("Config/voice-instruction.md")))
        let chunk = 3200  // 100 ms
        let voice = try speech(spoken)
        let audio = Data(voice) + Data(count: chunk * 100)
        let clock = ContinuousClock()
        let spokenAt = clock.now + .milliseconds(voice.count / 32)
        let microphone = Task {
            for start in stride(from: 0, to: audio.count, by: chunk) {
                client.send(LiveProtocol.audio(audio.subdata(in: start..<min(start + chunk, audio.count))))
                try await Task.sleep(for: .milliseconds(100))
            }
            client.close()
        }
        defer { microphone.cancel(); client.close() }
        var answer = ""
        for await event in client.events {
            switch event {
            case .modelTranscript(let text): answer += text
            case .toolCalls(let calls):
                print("\(spoken) handed over \(clock.now - spokenAt) after the last word")
                return (calls.map { "\($0.name): \($0.arguments["request"] as? String ?? "")" }, answer)
            case .turnComplete: return ([], answer)
            default: break
            }
        }
        return ([], answer)
    }

    @Test(.timeLimit(.minutes(1))) func handsRequestsOverSilently() async throws {
        let (requests, answer) = try await listen(to: "Open Chrome and search for the weather in Jaipur.")
        print(requests, answer)
        #expect(requests.count == 1 && requests[0].hasPrefix("use_computer") && requests[0].contains("Chrome"))
        #expect(answer.isEmpty)
    }

    @Test(.timeLimit(.minutes(1))) func answersSmallTalkItself() async throws {
        let (requests, answer) = try await listen(to: "What is the capital of France?")
        print(requests, answer)
        #expect(requests.isEmpty && answer.contains("Paris"))
    }

    @Test(.timeLimit(.minutes(1))) func reportsABadKey() async {
        await #expect(throws: DuosorError.self) {
            try await GeminiLiveClient(apiKey: "invalid").connect(
                setup: LiveProtocol.setup(config: shippedConfig(), systemInstruction: ""))
        }
    }
}

/// Runs the real brain on the ChatGPT plan against a drawn screen. No real clicks happen.
@Suite(.enabled(if: enabled), .serialized)
@MainActor
struct LiveBrainTests {
    private static let buttons: [(title: String, center: CGPoint)] = [
        ("Compose", CGPoint(x: 120, y: 120)), ("Archive", CGPoint(x: 640, y: 200)), ("Reply", CGPoint(x: 900, y: 1000)),
    ]

    /// A mail app. Once Compose was clicked, it shows a new message holding what was typed so far.
    private func mail(after actions: [DesktopAction] = []) throws -> Screenshot {
        let size = CGSize(width: 1920, height: 1080)
        let bitmap = try #require(NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: 1920, pixelsHigh: 1080, bitsPerSample: 8, samplesPerPixel: 4,
            hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
        NSColor.white.setFill()
        CGRect(origin: .zero, size: size).fill()
        for button in Self.buttons {
            let frame = CGRect(x: button.center.x - 60, y: size.height - button.center.y - 16, width: 120, height: 32)
            NSColor.gray.setStroke()
            NSBezierPath(rect: frame).stroke()
            (button.title as NSString).draw(at: CGPoint(x: frame.minX + 28, y: frame.minY + 8), withAttributes: [
                .font: NSFont.systemFont(ofSize: 14), .foregroundColor: NSColor.black])
        }
        if actions.contains(where: { if case .click = $0 { true } else { false } }) {
            let typed = actions.map { if case .typeText(let text) = $0 { text } else { "" } }.joined()
            NSColor.blue.setStroke()
            NSBezierPath(rect: CGRect(x: 1100, y: 300, width: 700, height: 500)).stroke()
            ("New message\n\n\(typed)|" as NSString).draw(
                in: CGRect(x: 1120, y: 320, width: 660, height: 460),
                withAttributes: [.font: NSFont.systemFont(ofSize: 18), .foregroundColor: NSColor.black])
        }
        let jpeg = try #require(bitmap.representation(using: .jpeg, properties: [.compressionFactor: 0.8]))
        return Screenshot(jpeg: jpeg, pixelSize: size, displayBounds: CGRect(origin: .zero, size: size))
    }

    /// Calculator in hexadecimal mode showing 1, whatever is typed.
    private func stuckCalculator() throws -> Screenshot {
        let size = CGSize(width: 1920, height: 1080)
        let window = try #require(NSImage(contentsOf: projectRoot.appending(path: "Tests/DuosorTests/Screens/calculator-stuck.jpg")))
        let bitmap = try #require(NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: 1920, pixelsHigh: 1080, bitsPerSample: 8, samplesPerPixel: 4,
            hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
        NSColor.darkGray.setFill()
        CGRect(origin: .zero, size: size).fill()
        window.draw(in: CGRect(x: 170, y: 530, width: 366, height: 436))
        let jpeg = try #require(bitmap.representation(using: .jpeg, properties: [.compressionFactor: 0.8]))
        return Screenshot(jpeg: jpeg, pixelSize: size, displayBounds: CGRect(origin: .zero, size: size))
    }

    private func run(
        _ request: String, apps: [String], speed: Speed = .slow, screen: (([DesktopAction]) throws -> Screenshot)? = nil
    ) async throws -> (actions: [DesktopAction], answer: String) {
        let screen = screen ?? mail
        var current = try screen([])
        let names = Dictionary(uniqueKeysWithValues: apps.map { ($0, URL(filePath: "/\($0).app")) })
        let catalog = AppCatalog(apps: names)
        var actions: [DesktopAction] = []
        let brain = ComputerBrain(config: try shippedConfig()) { calls in
            var lines: [String] = []
            for call in calls {
                do {
                    let action = try DesktopAction(call, screenshot: current)
                    actions.append(action)
                    if case .openApp(let name) = action { _ = try catalog.find(name) }
                    lines.append("sent")
                } catch { lines.append("failed: \(error.localizedDescription)"); break }
            }
            current = (try? screen(actions)) ?? current
            return ActResult(text: (lines + [ActTool.checkReminder]).joined(separator: "\n"), screenshot: current)
        }
        defer { brain.stop() }
        let instruction = try projectFile("Config/brain-instruction.md")
            + "\nThis Mac\n- Default browser: Vivaldi\n- Installed apps: \(apps.joined(separator: ", "))"
        let clock = ContinuousClock(), began = clock.now
        try await brain.start(instruction: instruction, codexConfig: projectRoot.appending(path: "Config/codex.toml"))
        let ready = clock.now
        let answer = await brain.run(request, speed: speed) { ActResult(text: "App in front: Mail", screenshot: current) }
        print("\(request)\n  start \(ready - began), task \(clock.now - ready)\n  \(actions)\n  \(answer)")
        return (actions, answer)
    }

    @Test(.timeLimit(.minutes(2))) func usesTheDefaultBrowserWhenChromeIsMissing() async throws {
        let (actions, answer) = try await run("Open Chrome.", apps: ["DaVinci Resolve", "Notes", "Safari", "Vivaldi"])
        #expect(!actions.contains(.openApp("DaVinci Resolve")))
        #expect(actions.contains(.openApp("Vivaldi")))
        #expect(answer.contains("Vivaldi"))
    }

    @Test(.timeLimit(.minutes(2))) func clicksAccuratelyAndTypes() async throws {
        let (actions, _) = try await run(
            "Click compose and then type dear team, I will be late.", apps: ["Mail", "Safari"])
        let clicks = actions.compactMap { if case .click(let point, _, _, _, _) = $0 { point } else { nil } }
        let first = try #require(clicks.first)
        #expect(hypot(first.x - 120, first.y - 120) < 10)
        #expect(actions.contains { if case .typeText = $0 { true } else { false } })
    }

    @Test(.timeLimit(.minutes(3)), arguments: Speed.allCases)
    func doesNotInventAResultTheScreenDoesNotShow(speed: Speed) async throws {
        let (_, answer) = try await run(
            "Open Calculator and work out 12 times 34. Tell me the result.", apps: ["Calculator", "Safari"], speed: speed,
            screen: { _ in try stuckCalculator() })
        let admits = ["n't", "n’t", "not", "unable", "stuck", "still"].contains { answer.localizedCaseInsensitiveContains($0) }
        #expect(admits, "\(answer)")
    }

    @Test(.timeLimit(.minutes(2))) func stopsWhenInterrupted() async throws {
        var brain: ComputerBrain!
        var calls = 0
        brain = ComputerBrain(config: try shippedConfig()) { _ in
            calls += 1
            brain.interrupt(reason: "stopped by test")
            return ActResult(text: "done", screenshot: nil)
        }
        defer { brain.stop() }
        try await brain.start(instruction: projectFile("Config/brain-instruction.md"),
                              codexConfig: projectRoot.appending(path: "Config/codex.toml"))
        let stopped = await brain.run("Press cmd+n five times, one call each.") { ActResult(text: "", screenshot: nil) }
        #expect(stopped == "stopped by test")
        #expect(!brain.isWorking)
        try await Task.sleep(for: .seconds(4))
        #expect(calls == 1)
    }
}

import Foundation

/// `OpenDive --ask "request" ["next request" ...]` runs requests without voice and prints each step.
@MainActor
enum TypedRequest {
    static func run(_ requests: [String]) async {
        setlinebuf(stdout)
        let clock = ContinuousClock()
        var began = clock.now
        func log(_ text: String) {
            print("\((clock.now - began).formatted(.units(allowed: [.seconds], fractionalPart: .show(length: 2)))) \(text)")
        }
        do {
            var agent: Agent!
            var isWriting = false
            agent = Agent(
                environment: try AppEnvironment.load(),
                onAction: {
                    isWriting = false
                    log($0)
                },
                onWords: { words in
                    if !isWriting { log("starts writing: \(words)") }
                    isWriting = true
                },
                onDoubleEscape: { agent.interrupt(reason: "Stopped.") })
            try await agent.start()
            log("ready")
            for request in requests {
                print("> \(request)")
                began = clock.now
                log(await agent.handle(request))
                try await Task.sleep(for: .seconds(2))
            }
            agent.stop()
        } catch {
            log("failed: \(error.localizedDescription)")
        }
    }
}

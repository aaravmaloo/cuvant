import AppKit

/// The ChatGPT account the brain runs on. Codex does the sign-in, in the user's browser.
@MainActor
@Observable
final class ChatGPTAccount {
    enum State: Equatable {
        case checking, signedOut, waitingForBrowser, codexMissing
        case signedIn(email: String, plan: String)
        case failed(String)
    }

    private(set) var state = State.checking
    @ObservationIgnored var onSignIn: () -> Void = {}
    @ObservationIgnored private var connection: CodexConnection?
    @ObservationIgnored private var signInPage: URL?

    func check() async {
        state = .checking
        await attempt {
            try await self.connect(newLogin: false)
            try await self.readAccount()
        }
    }

    func signIn() async {
        state = .waitingForBrowser
        await attempt {
            try await self.connect(newLogin: true)
            let login = try await self.connection?.request("account/login/start", ["type": "chatgpt"])
            guard let page = (login?["authUrl"] as? String).flatMap(URL.init) else {
                throw CuvantError("ChatGPT did not open a sign-in page.")
            }
            self.signInPage = page
            self.openSignInPage()
        }
    }

    func openSignInPage() {
        if let signInPage { NSWorkspace.shared.open(signInPage) }
    }

    func disconnect() {
        connection?.stop()
        connection = nil
    }

    private func connect(newLogin: Bool) async throws {
        disconnect()
        let connection = CodexConnection()
        connection.onMessage = { [weak self] in self?.receive($0) }
        self.connection = connection
        try await connection.start(home: CodexHome.prepare(codexConfig: AppConfig.codexConfig, newLogin: newLogin))
    }

    private func readAccount() async throws {
        let response = try await connection?.request("account/read", ["refreshToken": false])
        guard let account = response?["account"] as? [String: Any], account["type"] as? String == "chatgpt" else {
            return state = .signedOut
        }
        state = .signedIn(email: account["email"] as? String ?? "ChatGPT",
                          plan: (account["planType"] as? String ?? "").capitalized)
    }

    private func receive(_ message: CodexConnection.Message) {
        switch message["method"] as? String {
        case CodexConnection.missing: state = .codexMissing
        case "account/login/completed":
            let result = message["params"] as? [String: Any]
            guard result?["success"] as? Bool == true else {
                return state = .failed(result?["error"] as? String ?? "The sign-in did not finish.")
            }
            onSignIn()
            Task { await attempt { try await self.readAccount() } }
        default: break
        }
    }

    private func attempt(_ work: () async throws -> Void) async {
        do { try await work() } catch {
            if state != .codexMissing { state = .failed(error.localizedDescription) }
        }
    }
}

import Foundation

/// One Live session. Sends are queued in call order, so audio, frames and tool results stay in sequence.
final class GeminiLiveClient {
    private static let maxMessageBytes = 16 * 1024 * 1024

    let events: AsyncStream<LiveEvent>
    private let continuation: AsyncStream<LiveEvent>.Continuation
    private let socket: URLSessionWebSocketTask

    init(apiKey: String) {
        var request = URLRequest(url: LiveProtocol.endpoint)
        request.setValue(apiKey, forHTTPHeaderField: "x-goog-api-key")
        socket = URLSession.shared.webSocketTask(with: request)
        socket.maximumMessageSize = Self.maxMessageBytes
        (events, continuation) = AsyncStream.makeStream()
    }

    func connect(setup: [String: Any]) async throws {
        socket.resume()
        send(setup)
        do {
            guard LiveProtocol.events(from: try await receive()).contains(.setupComplete) else {
                throw OpenDiveError("Gemini did not accept the session setup.")
            }
        } catch {
            throw OpenDiveError("Could not connect to Gemini: \(closeReason(error))")
        }
        Task { await self.receiveUntilClosed() }
    }

    func send(_ message: [String: Any]) {
        guard let data = try? JSONSerialization.data(withJSONObject: message) else { return }
        // A failed send also fails the receive loop, which reports the reason.
        socket.send(.string(String(decoding: data, as: UTF8.self))) { _ in }
    }

    func close() {
        socket.cancel(with: .normalClosure, reason: nil)
        continuation.finish()
    }

    private func receiveUntilClosed() async {
        do {
            while true { LiveProtocol.events(from: try await receive()).forEach { continuation.yield($0) } }
        } catch {
            continuation.yield(.closed(closeReason(error)))
            continuation.finish()
        }
    }

    private func receive() async throws -> Data {
        switch try await socket.receive() {
        case .data(let data): data
        case .string(let text): Data(text.utf8)
        @unknown default: Data()
        }
    }

    private func closeReason(_ error: Error) -> String {
        guard let reason = socket.closeReason, !reason.isEmpty else { return error.localizedDescription }
        return String(decoding: reason, as: UTF8.self)
    }
}

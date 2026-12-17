import Foundation

/// How much harm a step could do. It sets how long the user holds Tab to allow it.
enum Severity: String, CaseIterable, Decodable {
    case none, low, medium, high
}

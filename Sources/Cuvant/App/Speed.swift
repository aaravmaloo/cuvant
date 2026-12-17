import Foundation

/// How much time the brain takes for a request. The user switches it in the menu or on the badge,
/// and it counts from the next request on.
enum Speed: String, CaseIterable {
    case fast, slow

    static let defaultsKey = "speed"

    static var current: Speed {
        get { UserDefaults.standard.string(forKey: defaultsKey).flatMap(Speed.init) ?? .slow }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: defaultsKey) }
    }

    var title: String {
        switch self {
        case .fast: "Fast"
        case .slow: "Slow"
        }
    }

    var explanation: String {
        switch self {
        case .fast: "Quick answers and simple drawings"
        case .slow: "Thinks longer, checks its work, draws in detail"
        }
    }

    /// The symbols macOS itself uses for speed.
    var symbol: String {
        switch self {
        case .fast: "hare.fill"
        case .slow: "tortoise.fill"
        }
    }

    var other: Speed { self == .fast ? .slow : .fast }
}

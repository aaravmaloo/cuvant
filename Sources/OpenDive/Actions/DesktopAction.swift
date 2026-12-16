import CoreGraphics
import Foundation

enum DesktopAction: Equatable {
    enum Direction: String { case up, down, left, right }

    /// Points are global desktop points with a top-left origin.
    case click(CGPoint, rightButton: Bool, count: Int, modifiers: CGEventFlags, purpose: String)
    case clickElement(id: Int, purpose: String)
    case listElements
    case move(CGPoint)
    case drag(from: CGPoint, to: CGPoint, purpose: String)
    case typeText(String)
    case pressKeys(KeyCombo, purpose: String)
    case scroll(CGPoint, Direction, lines: Int)
    case openApp(String)
    case openURL(URL)
    case wait(seconds: Double)
    /// Drawn on the overlay. These never touch an app.
    case draw(Drawing)
    case clearDrawings

    private static let defaultScrollLines = 10.0
    private static let maxScrollLines = 100.0
    private static let maxWaitSeconds = 10.0

    struct Arguments {
        let values: [String: Any]

        func string(_ name: String) throws -> String {
            guard let value = values[name] as? String else { throw OpenDiveError("Missing \(name).") }
            return value
        }
        func number(_ name: String) throws -> Double {
            guard let value = values[name] as? Double else { throw OpenDiveError("Missing \(name).") }
            return value
        }
    }

    /// Coordinates refer to the screenshot the brain last saw.
    init(_ arguments: Arguments, screenshot: Screenshot?) throws {
        func point(_ x: String = "x", _ y: String = "y") throws -> CGPoint {
            guard let screenshot else { throw OpenDiveError("Take a screenshot first by passing no actions.") }
            return try screenshot.screenPoint(x: arguments.number(x), y: arguments.number(y))
        }

        switch try arguments.string("type") {
        case "click":
            let count = (try? arguments.number("count")) ?? 1
            self = .click(
                try point(), rightButton: (try? arguments.string("button")) == "right",
                count: Int(min(max(count, 1), 3)),
                modifiers: try KeyCombo.modifierFlags((try? arguments.string("modifiers")) ?? ""),
                purpose: try arguments.string("purpose"))
        case "click_element":
            self = .clickElement(id: Int(try arguments.number("id")), purpose: try arguments.string("purpose"))
        case "list_elements": self = .listElements
        case "move": self = .move(try point())
        case "drag":
            self = .drag(from: try point(), to: try point("to_x", "to_y"), purpose: try arguments.string("purpose"))
        case "type_text": self = .typeText(try arguments.string("text"))
        case "press_keys":
            self = .pressKeys(try KeyCombo(arguments.string("keys")), purpose: try arguments.string("purpose"))
        case "scroll":
            guard let direction = Direction(rawValue: try arguments.string("direction")) else {
                throw OpenDiveError("Unknown scroll direction.")
            }
            let lines = (try? arguments.number("lines")) ?? Self.defaultScrollLines
            self = .scroll(try point(), direction, lines: Int(min(max(lines, 1), Self.maxScrollLines)))
        case "open_app": self = .openApp(try arguments.string("name"))
        case "open_url":
            // Other schemes can open files or trigger actions in apps.
            guard let url = URL(string: try arguments.string("url")), ["http", "https"].contains(url.scheme?.lowercased()),
                  url.host() != nil else { throw OpenDiveError("Only full http and https addresses can be opened.") }
            self = .openURL(url)
        case "draw_circle":
            let corner = try point()
            guard let screenshot else { throw OpenDiveError("Take a screenshot first by passing no actions.") }
            let size = screenshot.screenSize(width: try arguments.number("width"), height: try arguments.number("height"))
            self = .draw(.circle(CGRect(origin: corner, size: size)))
        case "draw_arrow": self = .draw(.arrow(from: try point(), to: try point("to_x", "to_y")))
        case "write_note": self = .draw(.note(try arguments.string("text"), at: try point()))
        case "clear_drawings": self = .clearDrawings
        case "wait": self = .wait(seconds: min(max(try arguments.number("seconds"), 0), Self.maxWaitSeconds))
        case let type: throw OpenDiveError("Unknown action: \(type)")
        }
    }

    /// Where the pointer goes first. Elements are looked up by the executor.
    var point: CGPoint? {
        switch self {
        case .click(let point, _, _, _, _), .move(let point), .drag(let point, _, _), .scroll(let point, _, _): point
        default: nil
        }
    }

    /// Goes to whatever has the keyboard focus.
    var usesKeyboard: Bool {
        switch self {
        case .typeText, .pressKeys: true
        default: false
        }
    }

    /// For the menu and the log. Typed text is left out because it can be private.
    var summary: String {
        switch self {
        case .click(_, _, _, _, let purpose), .clickElement(_, let purpose), .drag(_, _, let purpose): purpose
        case .listElements: "list controls"
        case .move: "move the pointer"
        case .typeText(let text): "type \(text.count) characters"
        case .pressKeys(let combo, let purpose): "press \(combo.name): \(purpose)"
        case .scroll(_, let direction, _): "scroll \(direction.rawValue)"
        case .openApp(let name): "open \(name)"
        case .openURL(let url): "open \(url.host() ?? "a website")"
        case .draw(.circle): "draw a circle"
        case .draw(.arrow): "draw an arrow"
        case .draw(.note): "write a note"
        case .clearDrawings: "clear the drawings"
        case .wait(let seconds): "wait \(seconds.formatted()) s"
        }
    }
}

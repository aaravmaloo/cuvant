import Foundation

/// The brain's only tool: a list of desktop actions, answered with a screenshot. `DesktopAction` parses each one.
enum ActTool {
    static let name = "act"

    /// Ends every report that has a screenshot. Without it the model tends to assume its input worked.
    static let checkReminder = "Sent does not mean it worked. Read the screenshot: does it show what you expected? "
        + "If not, fix it or say what went wrong. Only report a result you can read there."

    static let specification: [String: Any] = [
        "type": "function",
        "name": name,
        "description": "Use the mouse, keyboard and apps. Runs the actions in order, stops at the first failure, "
            + "and returns what happened with a new screenshot. Pass an empty list to just look again.",
        "inputSchema": [
            "type": "object",
            "properties": ["actions": ["type": "array", "items": ["anyOf": actions]] as [String: Any]],
            "required": ["actions"],
            "additionalProperties": false,
        ] as [String: Any],
    ]

    private static let x = field("integer", "Pixels from the left of the latest screenshot")
    private static let y = field("integer", "Pixels from the top of the latest screenshot")
    private static let purpose = field("string", "What this does, such as 'open the Downloads folder' or 'send the email'")

    private static let actions: [[String: Any]] = [
        action("click", ["x": x, "y": y, "purpose": purpose], optional: [
            "button": choice(["left", "right"]),
            "count": field("integer", "2 for a double click, 3 for a triple click"),
            "modifiers": field("string", "Keys to hold, such as 'cmd' or 'shift'"),
        ]),
        action("click_element", ["id": field("integer", "Id from the latest list_elements"), "purpose": purpose]),
        action("list_elements", [:]),
        action("move", ["x": x, "y": y]),
        action("drag", ["x": x, "y": y, "to_x": x, "to_y": y, "purpose": purpose]),
        action("type_text", ["text": field("string", "Typed into the focused field. A line break presses Return")]),
        action("press_keys", [
            "keys": field("string", "Such as 'return', 'cmd+t' or 'cmd+shift+4'"), "purpose": purpose,
        ]),
        action("scroll", ["x": x, "y": y, "direction": choice(["up", "down", "left", "right"])], optional: [
            "lines": field("integer", "Usually 5 to 30"),
        ]),
        action("open_app", ["name": field("string", "Installed app name")]),
        action("open_url", ["url": field("string", "Full http or https address")]),
        action("draw_circle", [
            "x": field("integer", "Left edge of the circled area"), "y": field("integer", "Top edge of the circled area"),
            "width": field("integer", "Pixels"), "height": field("integer", "Pixels"),
        ]),
        action("draw_arrow", ["x": x, "y": y, "to_x": x, "to_y": y]),
        action("write_note", ["x": x, "y": y, "text": field("string", "A few words")]),
        action("clear_drawings", [:]),
        action("wait", ["seconds": field("number", "Up to 10, for loading")]),
    ]

    private static func action(
        _ type: String, _ required: [String: Any], optional: [String: Any] = [:]
    ) -> [String: Any] {
        ["type": "object",
         "properties": required.merging(optional) { first, _ in first }.merging(["type": choice([type])]) { $1 },
         "required": ["type"] + required.keys.sorted(),
         "additionalProperties": false]
    }

    private static func field(_ type: String, _ description: String) -> [String: Any] {
        ["type": type, "description": description]
    }
    private static func choice(_ values: [String]) -> [String: Any] { ["type": "string", "enum": values] }
}

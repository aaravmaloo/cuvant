/// The voice model cannot act by itself. It can only hand requests to the brain.
enum VoiceTools {
    static let useComputer = "use_computer"
    static let stopComputer = "stop_computer"

    /// NON_BLOCKING lets the conversation continue while the brain works.
    static let declarations: [[String: Any]] = [
        [
            "name": useComputer,
            "description": "Hand a request about the user's Mac to the computer agent, which sees the screen and "
                + "controls the mouse, keyboard, apps and websites. The result arrives when the work is done. "
                + "While it works, call this again to add or correct something.",
            "behavior": "NON_BLOCKING",
            "parameters": [
                "type": "OBJECT",
                "properties": ["request": ["type": "STRING", "description": "The full request in the user's words"]],
                "required": ["request"],
            ] as [String: Any],
        ],
        [
            "name": stopComputer,
            "description": "Stop what the computer agent is doing right now.",
            "behavior": "NON_BLOCKING",
        ],
    ]
}

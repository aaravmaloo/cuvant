import Foundation

/// What an action would touch, read from the screen rather than from the model.
struct ActionTarget {
    var label = ""
    var appBundleID = ""
    var isSecureField = false
    var isOpenDive = false
}

enum SafetyDecision: Equatable {
    case allow
    case confirm(String)
    case refuse(String)
}

struct SafetyGate {
    let config: AppConfig

    func evaluate(_ action: DesktopAction, target: ActionTarget) -> SafetyDecision {
        // Otherwise the model could approve its own requests.
        if target.isOpenDive { return .refuse("OpenDive cannot control its own windows.") }

        switch action {
        case .click(_, _, _, _, let purpose), .clickElement(_, let purpose), .drag(_, _, let purpose):
            guard isSensitive(target.label) || isSensitive(purpose) else { return .allow }
            return .confirm(target.label.isEmpty ? purpose : "“\(target.label)”: \(purpose)")
        case .pressKeys(let combo, let purpose):
            let sensitiveShortcut = config.confirmShortcuts.contains { (try? KeyCombo($0))?.name == combo.name }
            let sensitivePurpose = !combo.onlyNavigates && isSensitive(purpose)
            guard sensitiveShortcut || sensitivePurpose || (combo.isReturn && returnIsRisky(target)) else {
                return .allow
            }
            return .confirm("Press \(combo.name): \(purpose)")
        case .typeText(let text):
            if target.isSecureField { return .confirm("Type into a password field") }
            if text.contains(where: \.isNewline), returnIsRisky(target) { return .confirm("Type and submit: \(text)") }
            return .allow
        case .listElements, .move, .scroll, .openApp, .openURL, .wait, .draw, .clearDrawings:
            return .allow
        }
    }

    /// In chat apps Return sends, and in terminals it runs a command.
    private func returnIsRisky(_ target: ActionTarget) -> Bool {
        config.confirmReturnInApps.contains(target.appBundleID)
    }

    private func isSensitive(_ text: String) -> Bool {
        config.confirmWords.contains { word in
            text.range(of: "\\b\(NSRegularExpression.escapedPattern(for: word))\\b",
                       options: [.regularExpression, .caseInsensitive]) != nil
        }
    }
}

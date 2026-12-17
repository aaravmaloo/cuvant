import Foundation

/// What an action would touch, read from the screen rather than from the model.
struct ActionTarget {
    var label = ""
    var appName = ""
    var appBundleID = ""
    var isSecureField = false
    var isCuvant = false
}

/// What the user reads before allowing a step.
struct ApprovalQuestion: Equatable {
    let title: String
    var detail = ""
}

enum SafetyDecision: Equatable {
    case allow
    /// Might be harmful, so Gemini decides whether to ask.
    case judge(ApprovalQuestion)
    case ask(ApprovalQuestion)
    case refuse(String)
}

/// Sorts out the steps that cannot do harm. It is quick and careful rather than clever.
struct SafetyGate {
    let config: AppConfig

    /// `typed` is what was typed last, which Return would submit.
    func evaluate(_ action: DesktopAction, target: ActionTarget, typed: String = "") -> SafetyDecision {
        // Otherwise the model could approve its own requests.
        if target.isCuvant { return .refuse("Cuvant cannot control its own windows.") }

        switch action {
        case .click(_, _, _, _, let purpose), .clickElement(_, let purpose), .drag(_, _, let purpose):
            guard isSensitive(target.label) || isSensitive(purpose) else { return .allow }
            return .judge(ApprovalQuestion(title: purpose, detail: target.label))
        case .pressKeys(let combo, let purpose):
            let sensitiveShortcut = config.confirmShortcuts.contains { (try? KeyCombo($0))?.name == combo.name }
            let sensitivePurpose = !combo.onlyNavigates && isSensitive(purpose)
            guard sensitiveShortcut || sensitivePurpose || (combo.isReturn && returnIsRisky(target)) else {
                return .allow
            }
            return .judge(ApprovalQuestion(title: purpose, detail: combo.isReturn ? typed : ""))
        case .typeText(let text):
            if target.isSecureField { return .ask(ApprovalQuestion(title: "Type into a password field")) }
            if text.contains(where: \.isNewline), returnIsRisky(target) {
                return .judge(ApprovalQuestion(title: "Type and submit", detail: text))
            }
            return .allow
        case .listElements, .move, .scroll, .openApp, .openURL, .wait:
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

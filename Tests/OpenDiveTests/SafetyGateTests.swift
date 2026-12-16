import CoreGraphics
import Testing
@testable import OpenDive

struct SafetyGateTests {
    let gate: SafetyGate
    init() throws { gate = SafetyGate(config: try shippedConfig()) }

    private func needsConfirmation(_ action: DesktopAction, _ target: ActionTarget = ActionTarget()) -> Bool {
        if case .confirm = gate.evaluate(action, target: target) { true } else { false }
    }
    private func click(_ purpose: String) -> DesktopAction {
        .click(.zero, rightButton: false, count: 1, modifiers: [], purpose: purpose)
    }

    @Test func ordinaryActionsRunFreely() throws {
        #expect(!needsConfirmation(click("open the Sent folder"), ActionTarget(label: "Sent")))
        #expect(!needsConfirmation(.typeText("send it\nnow"), ActionTarget(appBundleID: "com.apple.Notes")))
        #expect(!needsConfirmation(.pressKeys(try KeyCombo("return"), purpose: "run the search")))
    }

    @Test func arrowKeysNeverNeedApproval() throws {
        #expect(!needsConfirmation(.pressKeys(try KeyCombo("down"), purpose: "Merge tiles")))
        #expect(needsConfirmation(.pressKeys(try KeyCombo("space"), purpose: "Merge the pull request")))
        #expect(needsConfirmation(click("Merge the pull request")))
    }

    @Test func screenLabelCountsEvenIfTheModelIsVague() {
        #expect(needsConfirmation(click("click the blue button"), ActionTarget(label: "Delete Account")))
        #expect(needsConfirmation(click("send the message")))
        #expect(needsConfirmation(.clickElement(id: 1, purpose: "continue"), ActionTarget(label: "Pay $20")))
    }

    @Test func returnIsSensitiveInTerminalsAndChats() throws {
        let terminal = ActionTarget(appBundleID: "com.apple.Terminal")
        #expect(needsConfirmation(.pressKeys(try KeyCombo("enter"), purpose: "run it"), terminal))
        #expect(needsConfirmation(.typeText("rm -rf x\n"), terminal))
        #expect(!needsConfirmation(.typeText("ls"), terminal))
    }

    @Test func shortcutsAndPasswordsNeedApproval() throws {
        #expect(needsConfirmation(.pressKeys(try KeyCombo("shift+cmd+delete"), purpose: "tidy up")))
        #expect(needsConfirmation(.typeText("x"), ActionTarget(isSecureField: true)))
    }

    @Test func cannotControlItself() {
        guard case .refuse = gate.evaluate(click("continue"), target: ActionTarget(label: "Allow", isOpenDive: true))
        else { Issue.record("expected a refusal"); return }
    }

    @Test func everyConfiguredShortcutIsValid() {
        for shortcut in gate.config.confirmShortcuts { #expect(throws: Never.self) { try KeyCombo(shortcut) } }
    }
}

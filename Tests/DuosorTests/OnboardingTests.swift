import Foundation
import Testing
@testable import Duosor

struct OnboardingTests {
    @Test func opensAtTheFirstThingThatIsMissing() {
        var progress = OnboardingStep.Progress()
        #expect(OnboardingStep.firstUnfinished(progress) == .welcome)
        progress.hasStarted = true
        #expect(OnboardingStep.firstUnfinished(progress) == .chatGPT)
        progress.isSignedIn = true
        #expect(OnboardingStep.firstUnfinished(progress) == .geminiKey)
        progress.hasKey = true
        #expect(OnboardingStep.firstUnfinished(progress) == .permissions)
        progress.hasPermissions = true
        #expect(OnboardingStep.firstUnfinished(progress) == .practice)
        progress.hasFinished = true
        #expect(OnboardingStep.firstUnfinished(progress) == nil)
    }

    @Test func comesBackWhenSomethingIsTakenAwayLater() {
        var progress = OnboardingStep.Progress(
            hasStarted: true, isSignedIn: true, hasKey: true, hasPermissions: false, hasFinished: true)
        #expect(OnboardingStep.firstUnfinished(progress) == .permissions)
        progress.isSignedIn = false
        #expect(OnboardingStep.firstUnfinished(progress) == .chatGPT)
    }

    @Test func keychainKeepsTheLatestValue() throws {
        let item = KeychainItem(service: "Duosor tests", account: UUID().uuidString)
        #expect(try item.read() == nil)
        defer { try? item.delete() }
        try item.write("first")
        try item.write("second")
        #expect(try item.read() == "second")
        try item.delete()
        #expect(try item.read() == nil)
    }
}

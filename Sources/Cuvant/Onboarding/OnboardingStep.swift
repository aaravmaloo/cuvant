import Foundation

/// The screens of the set-up, in order.
enum OnboardingStep: Int, CaseIterable {
    case welcome, chatGPT, geminiKey, permissions, practice, ready

    /// What is already done on this Mac.
    struct Progress {
        var hasStarted = false
        var isSignedIn = false
        var hasKey = false
        var hasPermissions = false
        var hasFinished = false

        static var current: Progress {
            Progress(hasStarted: UserDefaults.standard.bool(forKey: startedKey), isSignedIn: CodexHome.isSignedIn,
                     hasKey: (try? GeminiKey.saved()) != nil, hasPermissions: Permission.areAllAllowed,
                     hasFinished: UserDefaults.standard.bool(forKey: finishedKey))
        }

        static func markStarted() { UserDefaults.standard.set(true, forKey: startedKey) }
        static func markFinished() { UserDefaults.standard.set(true, forKey: finishedKey) }

        private static let startedKey = "onboardingStarted"
        private static let finishedKey = "onboardingFinished"
    }

    /// The first screen that still needs something. Nil when Cuvant can simply start.
    static func firstUnfinished(_ progress: Progress) -> OnboardingStep? {
        if !progress.hasStarted { return .welcome }
        if !progress.isSignedIn { return .chatGPT }
        if !progress.hasKey { return .geminiKey }
        if !progress.hasPermissions { return .permissions }
        return progress.hasFinished ? nil : .practice
    }
}

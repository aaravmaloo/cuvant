import Foundation

/// One open question about a step. Holding Tab allows the step, and the more serious it is, the longer the hold.
/// Escape refuses. The badge shows it.
@MainActor
@Observable
final class Approval {
    private(set) var question: ApprovalQuestion?
    private(set) var severity = Severity.medium
    private(set) var isHolding = false

    var holdSeconds: Double { seconds[severity] }

    @ObservationIgnored private let seconds: AppConfig.HoldSeconds
    @ObservationIgnored private var hold: Task<Void, Never>?
    @ObservationIgnored private var answer: CheckedContinuation<Bool, Never>?
    @ObservationIgnored private lazy var keys = ApprovalKeys { [weak self] event in
        switch event {
        case .tabDown: self?.startHold()
        case .tabUp: self?.endHold()
        case .escape: self?.refuse()
        }
    }

    init(config: AppConfig) { seconds = config.holdSeconds }

    func ask(_ question: ApprovalQuestion, severity: Severity) async -> Bool {
        self.severity = severity
        self.question = question
        keys.start()
        return await withCheckedContinuation { answer = $0 }
    }

    func startHold() {
        guard question != nil, hold == nil else { return }
        isHolding = true
        hold = Task {
            try? await Task.sleep(for: .seconds(holdSeconds))
            if !Task.isCancelled { resolve(true) }
        }
    }

    func endHold() {
        hold?.cancel()
        hold = nil
        isHolding = false
    }

    func refuse() { resolve(false) }

    private func resolve(_ allowed: Bool) {
        endHold()
        keys.stop()
        question = nil
        answer?.resume(returning: allowed)
        answer = nil
    }
}

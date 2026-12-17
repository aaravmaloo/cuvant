import SwiftUI

/// Cuvant's mark in the colour of the text around it. It breathes while it works.
struct CuvantSign: View {
    let isAwake: Bool
    let size: Double

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var breathes: Bool { isAwake && !reduceMotion }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: !breathes)) { context in
            (size > 32 ? CuvantMark.regular : .small)
                .scaleEffect(breathes ? 1 + 0.06 * sin(context.date.timeIntervalSinceReferenceDate * 4) : 1)
        }
        .frame(width: size, height: size)
        .animation(.easeInOut(duration: 0.4), value: isAwake)
        .accessibilityHidden(true)
    }
}

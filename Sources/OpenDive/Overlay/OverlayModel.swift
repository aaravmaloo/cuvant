import Observation
import SwiftUI

/// What the overlay shows on every display. Points are global, with a top-left origin.
@MainActor
@Observable
final class OverlayModel {
    var cursor: CGPoint?
    var words = ""
    var isThinking = false
    var drawings: [Drawing] = []
    /// Goes up with every click, which plays the ripple.
    var clicks = 0
}

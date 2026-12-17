import Observation
import SwiftUI

/// What the overlay shows on every display besides the canvas. Points are global, with a top-left origin.
@MainActor
@Observable
final class OverlayModel {
    var cursor: CGPoint?
    /// The brain's answer, written under the badge.
    var words = ""
    var isWriting = false
    /// Top center of the answer.
    var wordsPosition = CGPoint.zero
    /// Goes up with every click, which plays the ripple.
    var clicks = 0
    /// Goes up with every move, which leans the cursor that many degrees on its way.
    var moves = 0
    var lean = 0.0
}

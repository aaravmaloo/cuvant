import CoreGraphics

/// Something the brain draws over the user's apps. Points are global, with a top-left origin.
enum Drawing: Hashable {
    case circle(CGRect)
    case arrow(from: CGPoint, to: CGPoint)
    case note(String, at: CGPoint)
}

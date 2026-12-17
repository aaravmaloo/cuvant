import AppKit
import SwiftUI

/// The logo: a cursor drawn in one stroke that thins out. The paths are the ones in `brand/`.
struct CuvantMark: Shape {
    private static let gridSize = 64.0

    static let regular = CuvantMark(pathData: """
        M20.49 52.50L7.49 13.50A4.75 4.75 0 0 1 13.50 7.49L52.50 20.49A4.75 4.75 0 0 1 52.15 29.61\
        C49.24 30.11 46.95 30.82 45.35 31.58C43.74 32.34 42.85 33.07 42.31 33.87C41.77 34.66 41.47 35.74 41.89 37.49\
        C42.31 39.24 43.51 41.54 45.66 44.14C47.80 46.74 50.86 49.64 54.87 52.78A1.5 1.5 0 0 1 53.13 55.22\
        C49.84 53.07 47.05 51.02 44.72 49.04C42.38 47.06 40.49 45.16 39.02 43.27C37.55 41.38 36.48 39.48 35.91 37.49\
        C35.33 35.50 35.28 33.38 35.87 31.39C36.47 29.39 37.68 27.59 39.24 26.09L19.51 19.51L29.51 49.50\
        A4.75 4.75 0 0 1 20.49 52.50Z
        """)

    /// Has a thicker stroke, for about 32 points and below.
    static let small = CuvantMark(pathData: """
        M20.02 52.66L7.02 13.66A5.25 5.25 0 0 1 13.66 7.02L52.66 20.02A5.25 5.25 0 0 1 52.27 30.09\
        C49.42 30.65 47.20 31.41 45.72 32.17C44.24 32.93 43.54 33.59 43.15 34.19C42.76 34.79 42.51 35.57 42.92 37.10\
        C43.33 38.64 44.49 40.78 46.60 43.25C48.72 45.72 51.75 48.52 55.74 51.56A3 3 0 0 1 52.26 56.44\
        C49.05 54.29 46.32 52.22 44.00 50.21C41.69 48.20 39.79 46.25 38.30 44.30C36.80 42.34 35.68 40.37 35.04 38.29\
        C34.40 36.20 34.27 33.96 34.81 31.84C35.34 29.71 36.52 27.79 38.04 26.21L20.30 20.30L29.98 49.34\
        A5.25 5.25 0 0 1 20.02 52.66Z
        """)

    /// Where the rounded tip of `small` touches the diagonal, as a share of the frame.
    static let smallTip = 8.3 / gridSize

    private let outline: Path

    private init(pathData: String) {
        // The data is fixed, so a path that cannot be read is a mistake in this file.
        outline = try! SVGPath.parse(pathData)
    }

    func path(in rect: CGRect) -> Path {
        outline.applying(CGAffineTransform(translationX: rect.minX, y: rect.minY)
            .scaledBy(x: rect.width / Self.gridSize, y: rect.height / Self.gridSize))
    }

    /// For the menu bar, which colours it to suit the wallpaper.
    static let menuBarImage: NSImage = {
        let image = NSImage(size: NSSize(width: 18, height: 18), flipped: true) { rect in
            NSGraphicsContext.current?.cgContext.addPath(small.path(in: rect).cgPath)
            NSGraphicsContext.current?.cgContext.fillPath()
            return true
        }
        image.isTemplate = true
        return image
    }()
}

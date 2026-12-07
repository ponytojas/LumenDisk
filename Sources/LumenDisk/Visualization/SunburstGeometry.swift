import CoreGraphics

enum SunburstGeometry {
    nonisolated static func radii(forDepth depth: Int) -> (inner: Double, outer: Double) {
        switch depth {
        case 0: (0.36, 0.56)
        case 1: (0.575, 0.775)
        default: (0.79, 0.99)
        }
    }

    /// Like `radii(forDepth:)`, but continuing outwards past the last visible ring. A
    /// folder's deeper contents sit there, off the chart, until the map zooms into it.
    nonisolated static func extendedRadii(forDepth depth: Int) -> (inner: Double, outer: Double) {
        guard depth > 2 else { return radii(forDepth: depth) }
        let inner = 0.79 + 0.215 * Double(depth - 2)
        return (inner, inner + 0.2)
    }

    /// The sliver left empty between neighbouring slices. Drawing and hit testing share it.
    nonisolated static func gapDegrees(forSweep sweep: Double) -> Double {
        min(1.2, sweep * 0.12)
    }
}

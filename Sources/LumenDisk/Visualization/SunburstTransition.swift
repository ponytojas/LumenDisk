import Foundation

/// How the disk map gets from the folder it was showing to the one it shows now.
struct SunburstTransition: Sendable {
    enum Kind: Sendable, Equatable {
        /// First appearance: the rings sweep open.
        case appear
        /// Opening a folder: its slice grows until it fills the whole circle.
        case zoomIn(Slot)
        /// Going back: the circle shrinks into the slice it occupies in its parent.
        case zoomOut(Slot)
        /// Unrelated folders: one map fades into the other.
        case crossFade
    }

    /// The place a folder's own map occupies inside the map of an enclosing folder.
    struct Slot: Sendable, Equatable {
        let startDegrees: Double
        let endDegrees: Double
        let depth: Int

        init(_ segment: SunburstSegment) {
            startDegrees = segment.startDegrees
            endDegrees = segment.endDegrees
            depth = segment.depth
        }
    }

    /// One slice at a moment of the transition, in the same units as `SunburstSegment`.
    struct Frame: Sendable, Equatable {
        var startDegrees: Double
        var endDegrees: Double
        var innerRadiusRatio: Double
        var outerRadiusRatio: Double
        var opacity: Double
    }

    let kind: Kind
    /// The slices that were on screen before.
    let outgoing: [SunburstSegment]
    /// The animation phase at which this transition starts; it lasts one unit.
    let startPhase: Double

    static func make(
        fromRootID previousRootID: String?,
        segments previousSegments: [SunburstSegment],
        toRootID rootID: String,
        segments: [SunburstSegment],
        startPhase: Double
    ) -> SunburstTransition {
        let kind: Kind
        if previousRootID == nil {
            kind = .appear
        } else if let opened = previousSegments.first(where: { $0.id == rootID }) {
            kind = .zoomIn(Slot(opened))
        } else if let left = segments.first(where: { $0.id == previousRootID }) {
            kind = .zoomOut(Slot(left))
        } else {
            kind = .crossFade
        }
        return SunburstTransition(kind: kind, outgoing: previousSegments, startPhase: startPhase)
    }

    /// Where `segment` of a folder's own map is drawn while that map is `amount` of the
    /// way from sitting in `slot` (0) to filling the circle (1).
    static func frame(of segment: SunburstSegment, in slot: Slot, amount: Double) -> Frame {
        let slotSweep = slot.endDegrees - slot.startDegrees
        let slotStart = slot.startDegrees + (segment.startDegrees + 90) / 360 * slotSweep
        let slotEnd = slot.startDegrees + (segment.endDegrees + 90) / 360 * slotSweep
        let slotDepth = segment.depth + slot.depth + 1
        let slotRadii = SunburstGeometry.extendedRadii(forDepth: slotDepth)
        let radii = SunburstGeometry.radii(forDepth: segment.depth)

        func blend(_ from: Double, _ to: Double) -> Double {
            from + (to - from) * amount
        }
        return Frame(
            startDegrees: blend(slotStart, segment.startDegrees),
            endDegrees: blend(slotEnd, segment.endDegrees),
            innerRadiusRatio: blend(slotRadii.inner, radii.inner),
            outerRadiusRatio: blend(slotRadii.outer, radii.outer),
            // Rings that were off the chart while in the slot fade in as they arrive.
            opacity: slotDepth > 2 ? amount : 1
        )
    }
}

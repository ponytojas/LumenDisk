import CoreGraphics
import Testing
@testable import LumenDisk

struct SunburstHitTestingTests {
    @Test
    func resolvesTheSegmentAtThePointerRingAndAngle() throws {
        let inner = segment(id: "inner", depth: 0, start: -90, end: 90)
        let middle = segment(id: "middle", depth: 1, start: -90, end: 90)
        let outer = segment(id: "outer", depth: 2, start: -90, end: 90)
        let size = CGSize(width: 400, height: 400)

        let innerHit = SunburstHitTesting.segment(
            at: point(angle: 0, radiusRatio: 0.44, in: size),
            chartSize: size,
            segments: [inner, middle, outer]
        )
        let middleHit = SunburstHitTesting.segment(
            at: point(angle: 0, radiusRatio: 0.65, in: size),
            chartSize: size,
            segments: [inner, middle, outer]
        )
        let outerHit = SunburstHitTesting.segment(
            at: point(angle: 0, radiusRatio: 0.87, in: size),
            chartSize: size,
            segments: [inner, middle, outer]
        )

        #expect(innerHit?.id == inner.id)
        #expect(middleHit?.id == middle.id)
        #expect(outerHit?.id == outer.id)
    }

    @Test
    func returnsNothingInTheCenterBetweenRingsAndOutsideTheArc() {
        let segment = segment(id: "segment", depth: 0, start: -45, end: 45)
        let size = CGSize(width: 400, height: 400)

        #expect(
            SunburstHitTesting.segment(
                at: CGPoint(x: 200, y: 200),
                chartSize: size,
                segments: [segment]
            )?.id == nil
        )
        #expect(
            SunburstHitTesting.segment(
                at: point(angle: 180, radiusRatio: 0.44, in: size),
                chartSize: size,
                segments: [segment]
            )?.id == nil
        )
        #expect(
            SunburstHitTesting.segment(
                at: point(angle: 0, radiusRatio: gapBetweenInnerRings, in: size),
                chartSize: size,
                segments: [segment]
            )?.id == nil
        )
    }

    private var gapBetweenInnerRings: Double {
        (SunburstGeometry.radii(forDepth: 0).outer + SunburstGeometry.radii(forDepth: 1).inner) / 2
    }

    private func segment(
        id: String,
        depth: Int,
        start: Double,
        end: Double
    ) -> SunburstSegment {
        SunburstSegment(
            id: id,
            title: id,
            byteCount: 1,
            node: nil,
            startDegrees: start,
            endDegrees: end,
            depth: depth,
            ancestorIDs: [],
            rootBranchID: id,
            colorIndex: 0,
            siblingIndex: 0
        )
    }

    private func point(
        angle: Double,
        radiusRatio: Double,
        in size: CGSize
    ) -> CGPoint {
        let radians = angle * .pi / 180
        let radius = min(size.width, size.height) / 2 * radiusRatio
        return CGPoint(
            x: size.width / 2 + radius * cos(radians),
            y: size.height / 2 + radius * sin(radians)
        )
    }
}

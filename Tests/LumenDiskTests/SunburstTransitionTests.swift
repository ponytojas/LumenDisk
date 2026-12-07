import Testing
@testable import LumenDisk

struct SunburstTransitionTests {
    @Test
    func choosesTheTransitionFromHowTheTwoFoldersRelate() {
        let parentMap = [
            segment(id: "/a", depth: 0, start: -90, end: 90),
            segment(id: "/a/b", depth: 1, start: -90, end: 0)
        ]
        let childMap = [segment(id: "/a/b", depth: 0, start: -90, end: 270)]
        let unrelatedMap = [segment(id: "/z/y", depth: 0, start: -90, end: 270)]

        func kind(from: String?, _ old: [SunburstSegment], to: String, _ new: [SunburstSegment])
            -> SunburstTransition.Kind {
            SunburstTransition.make(
                fromRootID: from, segments: old, toRootID: to, segments: new, startPhase: 0
            ).kind
        }

        #expect(kind(from: nil, [], to: "/", parentMap) == .appear)
        #expect(kind(from: "/", parentMap, to: "/a", childMap) == .zoomIn(.init(parentMap[0])))
        #expect(kind(from: "/a", childMap, to: "/", parentMap) == .zoomOut(.init(parentMap[0])))
        #expect(kind(from: "/", parentMap, to: "/z", unrelatedMap) == .crossFade)
    }

    @Test
    func keepsTheOutgoingMapAndWhereTheAnimationStarts() {
        let old = [segment(id: "/a", depth: 0, start: -90, end: 90)]

        let transition = SunburstTransition.make(
            fromRootID: "/", segments: old, toRootID: "/a", segments: [], startPhase: 3
        )

        #expect(transition.outgoing.map(\.id) == ["/a"])
        #expect(transition.startPhase == 3)
    }

    @Test
    func aZoomStartsInsideTheSliceAndEndsFillingTheCircle() {
        // The opened folder took the right half of the inner ring.
        let slot = SunburstTransition.Slot(segment(id: "/a", depth: 0, start: 0, end: 180))
        // In its own map, this child takes the second quarter of the inner ring.
        let child = segment(id: "/a/b", depth: 0, start: 0, end: 90)

        let start = SunburstTransition.frame(of: child, in: slot, amount: 0)
        let end = SunburstTransition.frame(of: child, in: slot, amount: 1)

        // Second quarter of the slot, one ring further out: where the parent map drew it.
        #expect(start.startDegrees == 45)
        #expect(start.endDegrees == 90)
        #expect(start.innerRadiusRatio == SunburstGeometry.radii(forDepth: 1).inner)
        #expect(start.outerRadiusRatio == SunburstGeometry.radii(forDepth: 1).outer)
        #expect(start.opacity == 1)

        #expect(end.startDegrees == 0)
        #expect(end.endDegrees == 90)
        #expect(end.innerRadiusRatio == SunburstGeometry.radii(forDepth: 0).inner)
        #expect(end.outerRadiusRatio == SunburstGeometry.radii(forDepth: 0).outer)
    }

    @Test
    func ringsThatWereOffTheChartFadeInAsTheyArrive() {
        let slot = SunburstTransition.Slot(segment(id: "/a", depth: 1, start: 0, end: 180))
        let grandchild = segment(id: "/a/b/c", depth: 1, start: -90, end: 0)

        let start = SunburstTransition.frame(of: grandchild, in: slot, amount: 0)
        let halfway = SunburstTransition.frame(of: grandchild, in: slot, amount: 0.5)

        #expect(start.opacity == 0)
        #expect(start.innerRadiusRatio > SunburstGeometry.radii(forDepth: 2).outer)
        #expect(halfway.opacity == 0.5)
        #expect(halfway.innerRadiusRatio < start.innerRadiusRatio)
    }

    private func segment(id: String, depth: Int, start: Double, end: Double) -> SunburstSegment {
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
}

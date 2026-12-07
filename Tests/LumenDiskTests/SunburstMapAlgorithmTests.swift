import Testing
@testable import LumenDisk

struct SunburstMapAlgorithmTests {
    @Test
    func createsNestedSegmentsWithinTheirParents() throws {
        let leaf = FileNode.testFile(path: "/Root/Large/leaf.bin", bytes: 60)
        let nested = FileNode.testDirectory(
            path: "/Root/Large/Nested",
            children: [FileNode.testFile(path: "/Root/Large/Nested/deep.bin", bytes: 40)]
        )
        let large = FileNode.testDirectory(
            path: "/Root/Large",
            children: [leaf, nested]
        )
        let small = FileNode.testFile(path: "/Root/small.bin", bytes: 20)
        let root = FileNode.testDirectory(
            path: "/Root",
            children: [large, small]
        )

        let segments = SunburstMapAlgorithm.segments(root: root)
        let largeSegment = try #require(segments.first { $0.id == large.id })
        let leafSegment = try #require(segments.first { $0.id == leaf.id })
        let deepSegment = try #require(segments.first { $0.title == "deep.bin" })

        #expect(largeSegment.depth == 0)
        #expect(leafSegment.depth == 1)
        #expect(deepSegment.depth == 2)
        #expect(leafSegment.startDegrees >= largeSegment.startDegrees)
        #expect(leafSegment.endDegrees <= largeSegment.endDegrees)
        #expect(deepSegment.ancestorIDs.count == 2)
        #expect(largeSegment.isRelated(to: deepSegment))
    }

    @Test
    func rootSegmentsCoverTheWholeCircle() throws {
        let root = FileNode.testDirectory(
            path: "/Root",
            children: [
                FileNode.testFile(path: "/Root/a", bytes: 75),
                FileNode.testFile(path: "/Root/b", bytes: 25)
            ]
        )
        let rootSegments = SunburstMapAlgorithm.segments(root: root).filter { $0.depth == 0 }

        #expect(rootSegments.count == 2)
        #expect(rootSegments.first?.startDegrees == -90)
        #expect(rootSegments.last?.endDegrees == 270)
        #expect(abs(rootSegments.reduce(0) { $0 + $1.fraction } - 1) < 0.0001)
    }

    @Test
    func consolidatesTinySiblings() {
        let children = (0..<20).map { index in
            FileNode.testFile(path: "/Root/\(index)", bytes: Int64(20 - index))
        }
        let root = FileNode.testDirectory(
            path: "/Root",
            children: children
        )
        let rootSegments = SunburstMapAlgorithm.segments(root: root).filter { $0.depth == 0 }

        #expect(rootSegments.count <= 11)
        #expect(rootSegments.contains { $0.isAggregate })
    }
}

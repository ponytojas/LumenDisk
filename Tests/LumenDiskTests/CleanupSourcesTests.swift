import Foundation
import Testing
@testable import LumenDisk

struct CleanupSourcesTests {
    @Test
    func readsWhatDockerSaysItCouldGiveBack() {
        let output = """
        {"Active":"2","Reclaimable":"506.6MB (35%)","Size":"1.437GB","TotalCount":"4","Type":"Images"}
        {"Active":"2","Reclaimable":"0B (0%)","Size":"375.6kB","TotalCount":"2","Type":"Containers"}
        {"Active":"3","Reclaimable":"1.5GB (9%)","Size":"16.75GB","TotalCount":"3","Type":"Local Volumes"}
        {"Active":"0","Reclaimable":"774.5MB","Size":"774.5MB","TotalCount":"30","Type":"Build Cache"}
        {"Type":"Something New","Reclaimable":"1GB","TotalCount":"1"}
        not json
        """

        let usage = DockerInspector.parseUsage(output)

        #expect(usage == [
            .init(resource: .images, reclaimableByteCount: 506_600_000, totalCount: 4),
            .init(resource: .containers, reclaimableByteCount: 0, totalCount: 2),
            .init(resource: .volumes, reclaimableByteCount: 1_500_000_000, totalCount: 3),
            .init(resource: .buildCache, reclaimableByteCount: 774_500_000, totalCount: 30)
        ])
    }

    @Test(arguments: [
        ("0B", 0), ("12B (1%)", 12), ("375.6kB", 375_600), ("2MB", 2_000_000),
        ("1.437GB", 1_437_000_000), ("2TB", 2_000_000_000_000)
    ])
    func readsSizesTheWayDockerWritesThem(text: String, expected: Int64) {
        #expect(DockerInspector.parseByteCount(text) == expected)
    }

    @Test
    func refusesSizesItDoesNotUnderstand() {
        #expect(DockerInspector.parseByteCount("") == nil)
        #expect(DockerInspector.parseByteCount("lots") == nil)
        #expect(DockerInspector.parseByteCount("-5MB") == nil)
    }

    @Test
    func everyDockerPruneIsForcedSoItNeverWaitsForAnAnswer() {
        for resource in DockerResource.allCases {
            #expect(resource.pruneArguments.contains("prune"))
            #expect(resource.pruneArguments.contains("--force"))
        }
    }

    @Test
    func readsSnapshotDatesAndNothingElse() {
        let output = """
        Snapshot dates for disk /:
        2026-03-02-101500
        2026-03-01-093000
        com.apple.TimeMachine.2026-03-01-093000.local
        """

        let stamps = SnapshotInspector.parseDates(output)

        #expect(stamps == ["2026-03-01-093000", "2026-03-02-101500"])
        #expect(SnapshotInspector.date(fromStamp: "2026-03-02-101500") != nil)
        #expect(SnapshotInspector.date(fromStamp: "; rm -rf /") == nil)
        // A stamp that is not a date never reaches the command line.
        #expect(!SnapshotInspector.delete(stamp: "not-a-date"))
    }

    @Test
    func measuresAndEmptiesTheBin() throws {
        let home = try TemporaryFolder()
        defer { home.remove() }
        let bin = BinInspector(homePath: home.path)
        #expect(bin.contents() == nil)

        try home.write(".Trash/old.zip", bytes: 100_000)
        try home.write(".Trash/folder/inside.txt", bytes: 50_000)
        try home.write(".Trash/.DS_Store", bytes: 10)

        let contents = try #require(bin.contents())
        #expect(contents.itemCount == 2)
        #expect(contents.byteCount >= 150_000)

        #expect(bin.empty() == 0)
        #expect(bin.contents() == nil)
        #expect(FileManager.default.fileExists(atPath: bin.path))
    }

    @Test
    func deletesCachesOutrightOnlyWhenAskedTo() async throws {
        let home = try TemporaryFolder()
        defer { home.remove() }
        let cache = try home.makeFolder("Library/Caches/com.example.app")
        try home.write("Library/Caches/com.example.app/data", bytes: 1_000)
        let candidate = CleanupCandidate(
            path: cache.path,
            category: .appCaches,
            title: "Example",
            detail: "",
            byteCount: 1_000,
            lastModified: 0,
            isRecommended: false
        )

        let outcome = try await CleanupRemover(homePath: home.path, deletesCachesDirectly: true)
            .remove(candidate)

        #expect(outcome == .deleted)
        #expect(!FileManager.default.fileExists(atPath: cache.path))
    }

    @Test
    func refusesToRemoveAnythingShallow() async throws {
        let remover = CleanupRemover(homePath: "/Users/me", deletesCachesDirectly: true)
        let candidate = CleanupCandidate(
            path: "/Users/me",
            category: .appCaches,
            title: "Home",
            detail: "",
            byteCount: 1,
            lastModified: 0,
            isRecommended: false
        )

        await #expect(throws: (any Error).self) {
            try await remover.remove(candidate)
        }
    }
}

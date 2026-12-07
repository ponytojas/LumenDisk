import Foundation
import Testing
@testable import LumenDisk

struct ScanUpdaterTests {
    @Test
    func readingOnlyTheChangedFoldersGivesTheSameIndexAsScanningAgain() async throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        try folder.write("keep/untouched.txt", bytes: 5_000)
        try folder.write("docs/old.txt", bytes: 5_000)
        try folder.write("docs/grows.txt", bytes: 1_000)
        try folder.write("gone/file.txt", bytes: 9_000)
        try folder.write("app/package.json")
        try folder.write("app/node_modules/lib/index.js", bytes: 20_000)
        let before = try await scan(folder)

        try folder.delete("docs/old.txt")
        try folder.write("docs/grows.txt", bytes: 300_000)
        try folder.delete("gone")
        try folder.write("fresh/deep/inside.txt", bytes: 70_000)
        try folder.write("app/node_modules/lib/more.js", bytes: 90_000)
        try folder.write("app/.build/debug/output", bytes: 40_000)

        let changes = ["docs", "", "fresh/deep", "app/node_modules/lib", "app", "app/.build/debug"]
            .map { FileEventHistory.Change(path: path($0, in: folder), isRecursive: false) }
        let result = try #require(try ScanUpdater().apply(changes, to: before))
        let rescanned = try await scan(folder)

        #expect(FileNodeArchiveTests.description(of: result.root)
            == FileNodeArchiveTests.description(of: rescanned))
        #expect(result.root.descendant(atPath: path("gone", in: folder)) == nil)
        #expect(result.root.descendant(atPath: path("app/.build", in: folder))?.dependencyKind == .swiftPackage)
        // The folder nothing changed in is the very same subtree, not a copy read again.
        #expect(result.refreshedDirectoryCount == 6)
    }

    @Test
    func anUpdateSaysHowFarItHasGot() async throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        try folder.write("a/file.txt", bytes: 2_000)
        try folder.write("b/file.txt", bytes: 2_000)
        let before = try await scan(folder)
        try folder.write("a/more.txt", bytes: 2_000)
        try folder.write("b/more.txt", bytes: 2_000)

        // The history can name a folder more than once; it is one folder to read.
        let changes = ["a", "b", "a"]
            .map { FileEventHistory.Change(path: path($0, in: folder), isRecursive: false) }
        var reports: [ScanUpdateProgress] = []
        let result = try #require(try ScanUpdater().apply(changes, to: before) { reports.append($0) })

        let first = try #require(reports.first)
        #expect(first.changedDirectoryCount == 2)
        #expect(first.refreshedDirectoryCount == 0)
        #expect(first.fraction == 0)
        #expect(reports.allSatisfy { $0.refreshedDirectoryCount <= result.refreshedDirectoryCount })
        #expect(reports.map(\.refreshedDirectoryCount) == reports.map(\.refreshedDirectoryCount).sorted())
    }

    @Test
    func theFractionOfAnUpdateIsKnownOnceItsChangesAre() {
        var progress = ScanUpdateProgress()
        #expect(progress.fraction == nil)

        progress.changedDirectoryCount = 4
        progress.refreshedDirectoryCount = 1
        #expect(progress.fraction == 0.25)

        // New folders are read in full, so more can be read than were named.
        progress.refreshedDirectoryCount = 9
        #expect(progress.fraction == 1)

        #expect(ScanUpdateProgress(isComplete: true).fraction == 1)
    }

    @Test
    func aChangeBelowAnUnknownFolderReadsItsParentAgain() async throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        try folder.write("a/file.txt", bytes: 2_000)
        let before = try await scan(folder)

        // macOS may report only the innermost folder of something created at once.
        try folder.write("a/new/deeper/file.txt", bytes: 30_000)
        let changes = [FileEventHistory.Change(path: path("a/new/deeper", in: folder), isRecursive: false)]
        let result = try #require(try ScanUpdater().apply(changes, to: before))

        #expect(FileNodeArchiveTests.description(of: result.root)
            == FileNodeArchiveTests.description(of: try await scan(folder)))
    }

    @Test
    func asksForAFullScanWhenEverythingMayHaveChanged() async throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        try folder.write("a/file.txt")
        let root = try await scan(folder)
        let updater = ScanUpdater()

        let everything = [FileEventHistory.Change(path: folder.path, isRecursive: true)]
        #expect(try updater.apply(everything, to: root) == nil)

        let tooMany = (0...ScanUpdater.maximumChangeCount).map {
            FileEventHistory.Change(path: "\(folder.path)/\($0)", isRecursive: false)
        }
        #expect(try updater.apply(tooMany, to: root) == nil)

        let unchanged = try #require(try updater.apply([], to: root))
        #expect(unchanged.refreshedDirectoryCount == 0)
    }

    @Test
    func aSubtreeMacOSLostTrackOfIsScannedAgain() async throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        try folder.write("a/b/file.txt", bytes: 2_000)
        let before = try await scan(folder)

        try folder.write("a/b/c/d/file.txt", bytes: 50_000)
        try folder.write("a/b/file.txt", bytes: 9_000)
        let changes = [FileEventHistory.Change(path: path("a", in: folder), isRecursive: true)]
        let result = try #require(try ScanUpdater().apply(changes, to: before))

        #expect(FileNodeArchiveTests.description(of: result.root)
            == FileNodeArchiveTests.description(of: try await scan(folder)))
    }

    @Test
    func followsTheRealHistoryOfAFolder() async throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        try folder.write("a/file.txt", bytes: 2_000)
        let checkpoint = try #require(ScanCheckpoint.current(forPath: folder.path))
        let before = try await scan(folder)

        try folder.write("a/added.txt", bytes: 60_000)
        try folder.write("b/new.txt", bytes: 10_000)

        // macOS records changes a moment after they happen.
        var updated: FileNode?
        for _ in 0..<40 {
            updated = try await ScanUpdater().update(before, since: checkpoint)?.root
            if updated?.indexedFileCount == 3 { break }
            try await Task.sleep(for: .milliseconds(250))
        }
        let rescanned = try await scan(folder)
        #expect(updated.map(FileNodeArchiveTests.description) == FileNodeArchiveTests.description(of: rescanned))
    }

    @Test
    func aCheckpointFromAnotherHistoryIsNotTrusted() throws {
        let checkpoint = ScanCheckpoint(eventID: 1, volumeUUID: "not-a-volume")
        #expect(!checkpoint.isValid(forPath: "/"))
        #expect(FileEventHistory.changes(under: "/", since: checkpoint) == nil)
    }

    private func scan(_ folder: TemporaryFolder) async throws -> FileNode {
        try await DiskScanner().scan(url: folder.url) { _ in }
    }

    private func path(_ relativePath: String, in folder: TemporaryFolder) -> String {
        relativePath.isEmpty ? folder.path : "\(folder.path)/\(relativePath)"
    }
}

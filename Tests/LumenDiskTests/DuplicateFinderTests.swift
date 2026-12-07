import Foundation
import Testing
@testable import LumenDisk

@MainActor
struct DuplicateFinderTests {
    @Test
    func comparesOnlyFilesAPersonKeeps() {
        let megabyte: Int64 = 1_048_576
        let root = FileNode.testDirectory(
            path: "/Users/me",
            children: [
                .testFile(path: "/Users/me/a.mov", bytes: 5 * megabyte),
                .testFile(path: "/Users/me/small.txt", bytes: 10),
                .testDirectory(
                    path: "/Users/me/Documents",
                    children: [.testFile(path: "/Users/me/Documents/b.mov", bytes: 5 * megabyte)]
                ),
                .testDirectory(
                    path: "/Users/me/Library",
                    children: [.testFile(path: "/Users/me/Library/c.mov", bytes: 5 * megabyte)]
                ),
                .testDirectory(
                    path: "/Users/me/.cache",
                    children: [.testFile(path: "/Users/me/.cache/d.mov", bytes: 5 * megabyte)]
                ),
                .testDirectory(
                    path: "/Users/me/Tool.app",
                    children: [.testFile(path: "/Users/me/Tool.app/e.mov", bytes: 5 * megabyte)]
                ),
                .testDirectory(
                    path: "/Users/me/app/node_modules",
                    dependencyKind: .javaScript,
                    ownBytes: 50 * megabyte
                )
            ]
        )

        let candidates = DuplicateFinder(homePath: "/Users/me").candidates(in: root)

        #expect(Set(candidates.map(\.path)) == ["/Users/me/a.mov", "/Users/me/Documents/b.mov"])
    }

    @Test
    func groupsFilesWithTheSameContentsAndNothingElse() async throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let contents = Data((0..<200_000).map { UInt8(truncatingIfNeeded: $0 &* 31) })
        var differentEnd = contents
        differentEnd[differentEnd.count - 1] ^= 0xFF
        var differentStart = contents
        differentStart[0] ^= 0xFF

        for name in ["original.bin", "copies/one.bin", "copies/deep/two.bin"] {
            let url = folder.url.appending(path: name)
            try FileManager.default.createDirectory(
                at: url.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            try contents.write(to: url)
        }
        try differentEnd.write(to: folder.url.appending(path: "same-length-other-end.bin"))
        try differentStart.write(to: folder.url.appending(path: "same-length-other-start.bin"))
        try Data(repeating: 1, count: 150_000).write(to: folder.url.appending(path: "alone.bin"))
        // Another name for the same file is not a second copy.
        try FileManager.default.linkItem(
            at: folder.url.appending(path: "original.bin"),
            to: folder.url.appending(path: "hard-link.bin")
        )

        let root = try await DiskScanner().scan(url: folder.url) { _ in }
        var finder = DuplicateFinder(homePath: "/nowhere")
        finder.minimumByteCount = 100_000
        let groups = finder.duplicates(in: root)

        let group = try #require(groups.first)
        #expect(groups.count == 1)
        #expect(group.files.map(\.path).sorted() == [
            "\(folder.path)/copies/deep/two.bin",
            "\(folder.path)/copies/one.bin",
            "\(folder.path)/hard-link.bin"
        ].sorted() || group.files.map(\.path).sorted() == [
            "\(folder.path)/copies/deep/two.bin",
            "\(folder.path)/copies/one.bin",
            "\(folder.path)/original.bin"
        ].sorted())
        #expect(group.reclaimableByteCount == group.files.dropFirst().reduce(0) { $0 + $1.byteCount })
        // The shortest path comes first: it is the one kept by default.
        #expect(group.files.first?.path.count == group.files.map(\.path.count).min())
    }

    @Test
    func stopsWhenCancelled() async throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        try folder.write("a.bin", bytes: 200_000)
        try folder.write("b.bin", bytes: 200_000)
        let root = try await DiskScanner().scan(url: folder.url) { _ in }
        var finder = DuplicateFinder(homePath: "/nowhere")
        finder.minimumByteCount = 100_000

        #expect(finder.duplicates(in: root, isCancelled: { true }).isEmpty)
        #expect(finder.duplicates(in: root).count == 1)
    }

    @Test
    func oneCopyOfEachGroupAlwaysStays() async throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        try folder.write("a.bin", bytes: 200_000)
        try folder.write("sub/b.bin", bytes: 200_000)
        try folder.write("sub/c.bin", bytes: 200_000)
        let root = try await DiskScanner().scan(url: folder.url) { _ in }
        let model = DuplicatesModel()
        let scanID = UUID()

        model.show(scanID: scanID, liveScanIDs: [scanID])
        #expect(!model.hasResults)
        model.search(in: root, scanID: scanID, homePath: "/nowhere")
        for _ in 0..<500 where model.isSearching {
            try await Task.sleep(for: .milliseconds(10))
        }
        // Below the default minimum size nothing is compared.
        #expect(model.hasResults)
        #expect(model.groups.isEmpty)
    }

    @Test
    func clonesAreNotCountedAsSpaceToRecover() async throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let contents = Data((0..<200_000).map { UInt8(truncatingIfNeeded: $0 &* 17) })
        let other = Data((0..<200_000).map { UInt8(truncatingIfNeeded: $0 &* 13) })

        // A file, a clone of it, and a real copy.
        try contents.write(to: folder.url.appending(path: "a.bin"))
        try #require(clonefile("\(folder.path)/a.bin", "\(folder.path)/a-clone.bin", 0) == 0)
        try contents.write(to: folder.url.appending(path: "a-copy.bin"))
        // A file and its clone, with no real copy anywhere.
        try other.write(to: folder.url.appending(path: "b.bin"))
        try #require(clonefile("\(folder.path)/b.bin", "\(folder.path)/b-clone.bin", 0) == 0)

        let root = try await DiskScanner().scan(url: folder.url) { _ in }
        var finder = DuplicateFinder(homePath: "/nowhere")
        finder.minimumByteCount = 100_000
        let groups = finder.duplicates(in: root)

        // The second pair wastes nothing, so it is not reported.
        let group = try #require(groups.first)
        #expect(groups.count == 1)
        #expect(group.files.map(\.name).sorted() == ["a-clone.bin", "a-copy.bin", "a.bin"])
        // Of the two that would go, only the real copy has storage of its own.
        #expect(group.reclaimableByteCount == group.byteCountPerCopy)
        #expect(group.files.filter(group.sharesStorage).map(\.name).sorted() == ["a-clone.bin", "a.bin"])
    }

    @Test
    func removingClonesFreesTheirStorageOnlyOnce() {
        let files = [
            DuplicateFile(path: "/a", byteCount: 100, lastModified: 0, cloneID: 7),
            DuplicateFile(path: "/b", byteCount: 100, lastModified: 0, cloneID: 7),
            DuplicateFile(path: "/c", byteCount: 100, lastModified: 0, cloneID: 9),
            DuplicateFile(path: "/d", byteCount: 100, lastModified: 0)
        ]
        let group = DuplicateGroup(id: "digest", files: files)

        #expect(group.freedByteCount(removing: ["/b"]) == 0)
        #expect(group.freedByteCount(removing: ["/a", "/b"]) == 100)
        #expect(group.freedByteCount(removing: ["/b", "/c", "/d"]) == 200)
        #expect(group.reclaimableByteCount == 200)

        let model = DuplicatesModel()
        model.adopt([group], scanID: UUID())
        model.selectAllButOne()
        #expect(model.selectedByteCount == 200)
    }

    @Test
    func aCopyEditedSinceItWasComparedIsNotRemoved() async throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let contents = Data((0..<200_000).map { UInt8(truncatingIfNeeded: $0) })
        for name in ["one/a.bin", "one/b.bin", "two/a.bin", "two/b.bin"] {
            try FileManager.default.createDirectory(
                at: folder.url.appending(path: name).deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            // Two groups, told apart by their length.
            try (name.hasPrefix("one") ? contents : contents + contents)
                .write(to: folder.url.appending(path: name))
        }
        let root = try await DiskScanner().scan(url: folder.url) { _ in }
        var finder = DuplicateFinder(homePath: "/nowhere")
        finder.minimumByteCount = 100_000
        let groups = finder.duplicates(in: root)
        #expect(groups.count == 2)
        #expect(groups.flatMap(\.files).filter(\.isUnchanged).count == 4)

        let model = DuplicatesModel()
        model.adopt(groups, scanID: UUID())
        model.selectAllButOne()
        #expect(model.verifiedSelection().count == 2)

        // The copy that would stay is edited: what is selected in its group is no
        // longer known to be a copy of it.
        let kept = try #require(groups.first { $0.files[0].path.contains("/one/") }?.files[0])
        try Data(repeating: 9, count: 150_000).write(to: kept.url)

        #expect(!kept.isUnchanged)
        #expect(model.verifiedSelection().map(\.name) == ["b.bin"])
        #expect(model.verifiedSelection().first?.path.contains("/two/") == true)
    }

    @Test
    func refusesToSelectTheLastCopy() {
        let model = DuplicatesModel()
        let files = ["/a/x", "/a/b/x", "/a/b/c/x"].map {
            DuplicateFile(path: $0, byteCount: 100, lastModified: 0)
        }
        model.adopt([DuplicateGroup(id: "digest", files: files)], scanID: UUID())

        #expect(model.setSelected(true, for: files[0]))
        #expect(model.setSelected(true, for: files[1]))
        #expect(!model.setSelected(true, for: files[2]))
        #expect(model.selectedByteCount == 200)

        model.selectAllButOne()
        #expect(model.selection == ["/a/b/x", "/a/b/c/x"])

        model.didRemove(paths: ["/a/b/x", "/a/b/c/x"])
        // A single remaining file is no longer a duplicate of anything.
        #expect(model.groups.isEmpty)
        #expect(model.selection.isEmpty)
    }
}

import Foundation
import Testing
@testable import LumenDisk

struct DiskScannerTests {
    @Test
    func buildsACompleteSizeSortedTree() async throws {
        let rootURL = FileManager.default.temporaryDirectory
            .appending(path: UUID().uuidString, directoryHint: .isDirectory)
        let nestedURL = rootURL.appending(path: "Nested", directoryHint: .isDirectory)

        try FileManager.default.createDirectory(at: nestedURL, withIntermediateDirectories: true)
        try Data(repeating: 1, count: 16_384).write(to: rootURL.appending(path: "large.bin"))
        try Data(repeating: 2, count: 1_024).write(to: nestedURL.appending(path: "small.bin"))
        defer { try? FileManager.default.removeItem(at: rootURL) }

        let result = try await DiskScanner().scan(url: rootURL) { _ in }

        #expect(result.children.count == 2)
        #expect(result.children[0].byteCount >= result.children[1].byteCount)
        #expect(result.children.contains { $0.name == "large.bin" })
        #expect(result.children.first { $0.name == "Nested" }?.children.first?.name == "small.bin")
        #expect(result.byteCount > 0)

        let largeFile = try #require(result.children.first { $0.name == "large.bin" })
        let withoutLargeFile = try #require(result.removing(path: largeFile.path))
        #expect(withoutLargeFile.children.count == 1)
        #expect(withoutLargeFile.byteCount == result.byteCount - largeFile.byteCount)
        #expect(withoutLargeFile.indexedFileCount == result.indexedFileCount - 1)
    }

    @Test
    func ignoresNoFollowDirectoriesAtEveryDepth() async throws {
        let rootURL = FileManager.default.temporaryDirectory
            .appending(path: UUID().uuidString, directoryHint: .isDirectory)
        let topLevelIgnoredURL = rootURL
            .appending(path: ".nofollow", directoryHint: .isDirectory)
        let deepParentURL = rootURL
            .appending(path: "Outer/Inner/Deep", directoryHint: .isDirectory)
        let deeplyIgnoredURL = deepParentURL
            .appending(path: ".nofollow", directoryHint: .isDirectory)
        let retainedNoFollowFileURL = rootURL
            .appending(path: "Kept", directoryHint: .isDirectory)
            .appending(path: ".nofollow", directoryHint: .notDirectory)

        try FileManager.default.createDirectory(
            at: topLevelIgnoredURL,
            withIntermediateDirectories: true
        )
        try FileManager.default.createDirectory(
            at: deeplyIgnoredURL,
            withIntermediateDirectories: true
        )
        try FileManager.default.createDirectory(
            at: retainedNoFollowFileURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try Data(repeating: 1, count: 4_096).write(
            to: topLevelIgnoredURL.appending(path: "ignored.bin")
        )
        try Data(repeating: 2, count: 4_096).write(
            to: deeplyIgnoredURL.appending(path: "also-ignored.bin")
        )
        try Data(repeating: 3, count: 4_096).write(to: retainedNoFollowFileURL)
        defer { try? FileManager.default.removeItem(at: rootURL) }

        let result = try await DiskScanner().scan(url: rootURL) { _ in }
        let retainedPaths = allPaths(in: result)

        #expect(!retainedPaths.contains(topLevelIgnoredURL.path))
        #expect(!retainedPaths.contains(deeplyIgnoredURL.path))
        #expect(retainedPaths.contains(retainedNoFollowFileURL.path))
        #expect(result.indexedFileCount == 1)
    }

    @Test
    func cancellingTheCallerStopsTheScan() async throws {
        let rootURL = try makeTree(fileCount: 200)
        defer { try? FileManager.default.removeItem(at: rootURL) }

        let task = Task {
            try await DiskScanner().scan(url: rootURL) { _ in }
        }
        task.cancel()

        await #expect(throws: CancellationError.self) {
            _ = try await task.value
        }
    }

    @Test
    func aScannedFolderIsListedEvenWhenItsNameLooksLikeADependencyFolder() async throws {
        let rootURL = FileManager.default.temporaryDirectory
            .appending(path: UUID().uuidString, directoryHint: .isDirectory)
            .appending(path: "node_modules", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: rootURL, withIntermediateDirectories: true)
        try Data(repeating: 1, count: 4_096).write(to: rootURL.appending(path: "index.js"))
        defer { try? FileManager.default.removeItem(at: rootURL.deletingLastPathComponent()) }

        let result = try await DiskScanner().scan(url: rootURL) { _ in }

        #expect(result.dependencyKind == nil)
        #expect(result.children.map(\.name) == ["index.js"])
    }

    @Test
    func countsAHardLinkOnceEvenInsideADependencyFolder() async throws {
        let rootURL = FileManager.default.temporaryDirectory
            .appending(path: UUID().uuidString, directoryHint: .isDirectory)
        let storeURL = rootURL.appending(path: "store", directoryHint: .isDirectory)
        let modulesURL = rootURL.appending(path: "node_modules", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: storeURL, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: modulesURL, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: rootURL) }

        let original = storeURL.appending(path: "package.tgz")
        try Data(repeating: 7, count: 1_048_576).write(to: original)
        try FileManager.default.linkItem(at: original, to: modulesURL.appending(path: "package.tgz"))

        let result = try await DiskScanner().scan(url: rootURL) { _ in }
        let fileBytes = try #require(
            result.children.map(\.byteCount).max()
        )

        // One megabyte of data exists on disk, whichever of the two names it is filed under.
        #expect(fileBytes >= 1_048_576)
        #expect(result.byteCount < 2 * 1_048_576)
    }

    @Test
    func recordsTheNewestModificationInsideEachFolder() async throws {
        let rootURL = FileManager.default.temporaryDirectory
            .appending(path: UUID().uuidString, directoryHint: .isDirectory)
        let nestedURL = rootURL.appending(path: "Nested", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: nestedURL, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: rootURL) }

        let oldFile = rootURL.appending(path: "old.txt")
        let newFile = nestedURL.appending(path: "new.txt")
        try Data("a".utf8).write(to: oldFile)
        try Data("b".utf8).write(to: newFile)
        let future = Date(timeIntervalSince1970: 4_000_000_000)
        try FileManager.default.setAttributes([.modificationDate: future], ofItemAtPath: newFile.path)

        let result = try await DiskScanner().scan(url: rootURL) { _ in }

        #expect(result.lastModified == 4_000_000_000)
        #expect(result.child(named: "Nested")?.lastModified == 4_000_000_000)
        #expect(try #require(result.child(named: "old.txt")).lastModified < 4_000_000_000)
    }

    @Test
    func reportsAFolderThatCannotBeRead() async {
        let missingURL = FileManager.default.temporaryDirectory
            .appending(path: UUID().uuidString, directoryHint: .isDirectory)

        await #expect(throws: ScanFailure.self) {
            _ = try await DiskScanner().scan(url: missingURL) { _ in }
        }
    }

    @Test
    func aWideAndDeepTreeIsIndexedCompletelyByTheWorkers() async throws {
        let rootURL = try makeTree(fileCount: 600)
        defer { try? FileManager.default.removeItem(at: rootURL) }

        let result = try await DiskScanner().scan(url: rootURL) { _ in }

        #expect(result.indexedFileCount == 600)
        #expect(allPaths(in: result).count == 1 + 30 + 600)
        #expect(result.byteCount >= result.children.reduce(0) { $0 + $1.byteCount })
    }

    /// Thirty folders, nested three to a level, holding `fileCount` small files in total.
    private func makeTree(fileCount: Int) throws -> URL {
        let rootURL = FileManager.default.temporaryDirectory
            .appending(path: UUID().uuidString, directoryHint: .isDirectory)
        var directories: [URL] = []
        for index in 0..<30 {
            let parent = index < 3 ? rootURL : directories[(index - 3) / 3]
            let directory = parent.appending(path: "dir-\(index)", directoryHint: .isDirectory)
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            directories.append(directory)
        }
        for index in 0..<fileCount {
            try Data("x".utf8).write(
                to: directories[index % directories.count].appending(path: "file-\(index).txt")
            )
        }
        return rootURL
    }

    private func allPaths(in node: FileNode) -> Set<String> {
        node.children.reduce(into: Set([node.path])) { paths, child in
            paths.formUnion(allPaths(in: child))
        }
    }
}

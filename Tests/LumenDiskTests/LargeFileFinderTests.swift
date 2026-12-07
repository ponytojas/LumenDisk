import Foundation
import Testing
@testable import LumenDisk

struct LargeFileFinderTests {
    private let now = Date(timeIntervalSince1970: 2_000_000_000)
    private let day: Int64 = 86_400

    private var root: FileNode {
        let recent = Int64(now.timeIntervalSince1970) - 10 * day
        let old = Int64(now.timeIntervalSince1970) - 800 * day
        return .testDirectory(
            path: "/Users/me",
            children: [
                .testFile(path: "/Users/me/movie.MOV", bytes: 900, modified: old),
                .testFile(path: "/Users/me/notes.txt", bytes: 5, modified: recent),
                .testDirectory(
                    path: "/Users/me/deep",
                    children: [
                        .testDirectory(
                            path: "/Users/me/deep/deeper",
                            children: [
                                .testFile(path: "/Users/me/deep/deeper/backup.zip", bytes: 700, modified: recent),
                                .testFile(path: "/Users/me/deep/deeper/clip.mp4", bytes: 300, modified: recent),
                                .testFile(path: "/Users/me/deep/deeper/.DS_Store", bytes: 600, modified: 0)
                            ]
                        )
                    ]
                ),
                .testDirectory(
                    path: "/Users/me/node_modules",
                    dependencyKind: .javaScript,
                    ownBytes: 5_000
                )
            ]
        )
    }

    @Test
    func listsTheBiggestFilesWhereverTheyAre() {
        let files = LargeFileFinder(limit: 3, now: now).largestFiles(in: root)

        #expect(files.map(\.name) == ["movie.MOV", "backup.zip", ".DS_Store"])
        #expect(files.map(\.category) == [.video, .archives, .other])
        #expect(files[1].path == "/Users/me/deep/deeper/backup.zip")
    }

    @Test
    func filtersByKindAndByHowLongAFileHasGoneUnchanged() {
        let videos = LargeFileFinder(category: .video, now: now).largestFiles(in: root)
        #expect(videos.map(\.name) == ["movie.MOV", "clip.mp4"])

        // A file with no known date is never claimed to be old.
        let old = LargeFileFinder(age: .twoYears, now: now).largestFiles(in: root)
        #expect(old.map(\.name) == ["movie.MOV"])
    }

    @Test
    func keepsOnlyTheLimitHoweverManyFilesThereAre() {
        let many = FileNode.testDirectory(
            path: "/big",
            children: (1...5_000).map { .testFile(path: "/big/file-\($0)", bytes: Int64($0)) }
        )

        let files = LargeFileFinder(limit: 10).largestFiles(in: many)

        #expect(files.map(\.byteCount) == Array((4_991...5_000).reversed()).map(Int64.init))
    }

    @Test
    func tellsKindsOfFileApartByExtension() {
        #expect(FileCategory.category(forFileNamed: "Holiday.JPG") == .images)
        #expect(FileCategory.category(forFileNamed: "archive.tar.gz") == .archives)
        #expect(FileCategory.category(forFileNamed: "Installer.dmg") == .diskImages)
        #expect(FileCategory.category(forFileNamed: "main.swift") == .code)
        #expect(FileCategory.category(forFileNamed: "README") == .other)
        #expect(FileCategory.category(forFileNamed: ".gitignore") == .other)
    }

    @Test
    func splitsAFolderByKindOfFile() {
        let folder = FileNode.testDirectory(
            path: "/Users/me",
            ownBytes: 10,
            children: [
                .testFile(path: "/Users/me/a.mov", bytes: 500),
                .testFile(path: "/Users/me/b.mp4", bytes: 100),
                .testFile(path: "/Users/me/c.png", bytes: 50),
                .testDirectory(
                    path: "/Users/me/Tool.app",
                    children: [.testFile(path: "/Users/me/Tool.app/video.mov", bytes: 200)]
                ),
                .testDirectory(path: "/Users/me/node_modules", dependencyKind: .javaScript, ownBytes: 300)
            ]
        )

        let shares = FileTypeBreakdown.shares(of: folder)

        #expect(shares == [
            FileTypeShare(category: .video, byteCount: 600),
            FileTypeShare(category: .dependencies, byteCount: 300),
            FileTypeShare(category: .apps, byteCount: 200),
            FileTypeShare(category: .images, byteCount: 50),
            FileTypeShare(category: .other, byteCount: 10)
        ])
        #expect(shares.reduce(0) { $0 + $1.byteCount } == folder.byteCount)
    }

    @Test
    func findsANodeByItsPath() {
        #expect(root.node(atPath: "/Users/me")?.name == "me")
        #expect(root.node(atPath: "/Users/me/deep/deeper/clip.mp4")?.byteCount == 300)
        #expect(root.node(atPath: "/Users/me/deep/missing") == nil)
        #expect(root.node(atPath: "/Users/meow") == nil)
        #expect(root.node(atPath: "/Users") == nil)
    }
}

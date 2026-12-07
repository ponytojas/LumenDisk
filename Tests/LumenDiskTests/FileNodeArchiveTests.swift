import Foundation
import Testing
@testable import LumenDisk

struct FileNodeArchiveTests {
    @Test
    func aTreeSurvivesBeingSavedAndRead() throws {
        let root = FileNode.testDirectory(
            path: "/Users/me/dev",
            ownBytes: 4_096,
            modified: 100,
            children: [
                .testFile(path: "/Users/me/dev/ñandú 🦤.txt", bytes: 9_000_000_000, modified: 1_700_000_000),
                .testDirectory(
                    path: "/Users/me/dev/app",
                    children: [
                        .testFile(path: "/Users/me/dev/app/empty", bytes: 0),
                        .testDirectory(
                            path: "/Users/me/dev/app/node_modules",
                            dependencyKind: .javaScript,
                            ownBytes: 300,
                            modified: 50
                        )
                    ]
                ),
                .testDirectory(path: "/Users/me/dev/nothing")
            ]
        )

        let restored = try FileNodeArchive.decode(FileNodeArchive.encode(root))

        #expect(Self.description(of: restored) == Self.description(of: root))
        #expect(restored.indexedFileCount == 2)
        #expect(restored.indexedDirectoryCount == 4)
        #expect(restored.collapsedDependencyCount == 1)
        #expect(restored.descendant(atPath: "/Users/me/dev/app/node_modules")?.dependencyKind == .javaScript)
    }

    @Test
    func keepsTheRootOfADisk() throws {
        let root = FileNode.testDirectory(path: "/", children: [.testFile(path: "/a", bytes: 1)])

        let restored = try FileNodeArchive.decode(FileNodeArchive.encode(root))

        #expect(restored.path == "/")
        #expect(restored.children.map(\.path) == ["/a"])
    }

    @Test
    func refusesDataThatIsNotAnArchive() throws {
        #expect(throws: (any Error).self) {
            try FileNodeArchive.decode(Data("not an archive".utf8))
        }
        let truncated = try FileNodeArchive.encode(.testDirectory(path: "/a")).dropLast(3)
        #expect(throws: (any Error).self) {
            try FileNodeArchive.decode(Data(truncated))
        }
    }

    /// Every stored field of every node, in order.
    static func description(of node: FileNode) -> [String] {
        let kind = node.dependencyKind?.rawValue ?? "-"
        let own = "\(node.path)|\(node.byteCount)|\(node.lastModified)|\(node.isDirectory)|\(kind)"
            + "|\(node.indexedFileCount)|\(node.indexedDirectoryCount)|\(node.collapsedDependencyCount)"
        return [own] + node.children.flatMap(description)
    }
}

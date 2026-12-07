import Testing
@testable import LumenDisk

struct FileNodeTests {
    @Test
    func joinsAndSplitsPathsIncludingTheVolumeRoot() {
        #expect(FileNode.joinedPath("/", "Users") == "/Users")
        #expect(FileNode.joinedPath("/Users", "me") == "/Users/me")
        #expect(FileNode.joinedPath("", "/") == "/")
        #expect(FileNode.splitPath("/") == ("", "/"))
        #expect(FileNode.splitPath("/Users") == ("/", "Users"))
        #expect(FileNode.splitPath("/Users/me") == ("/Users", "me"))
        #expect(FileNode.testDirectory(path: "/").path == "/")
        #expect(FileNode.testFile(path: "/Users/me/a.txt", bytes: 1).path == "/Users/me/a.txt")
    }

    @Test
    func removingADeepItemUpdatesEveryAncestorAndKeepsSizeOrder() throws {
        let root = FileNode.testDirectory(
            path: "/Root",
            children: [
                .testDirectory(
                    path: "/Root/Big",
                    children: [
                        .testDirectory(
                            path: "/Root/Big/Inner",
                            children: [.testFile(path: "/Root/Big/Inner/huge.bin", bytes: 90)]
                        ),
                        .testFile(path: "/Root/Big/keep.bin", bytes: 10)
                    ]
                ),
                .testFile(path: "/Root/medium.bin", bytes: 50)
            ]
        )
        #expect(root.children.map(\.name) == ["Big", "medium.bin"])

        let updated = try #require(root.removing(path: "/Root/Big/Inner/huge.bin"))

        #expect(updated.byteCount == 60)
        #expect(updated.indexedFileCount == 2)
        #expect(updated.children.map(\.name) == ["medium.bin", "Big"])
        #expect(updated.descendant(atPath: "/Root/Big")?.byteCount == 10)
        #expect(updated.descendant(atPath: "/Root/Big/Inner")?.children.isEmpty == true)
        #expect(updated.descendant(atPath: "/Root/Big/Inner/huge.bin") == nil)
    }

    @Test
    func removingInsideACollapsedFolderShrinksItByTheGivenSize() throws {
        let root = FileNode.testDirectory(
            path: "/Home",
            children: [
                .testDirectory(path: "/Home/.npm", dependencyKind: .packageManagerCache, ownBytes: 500)
            ]
        )

        let updated = try #require(
            root.removing(path: "/Home/.npm/_cacache", unindexedByteCount: 400)
        )

        #expect(updated.byteCount == 100)
        #expect(updated.children.first?.byteCount == 100)
        #expect(updated.collapsedDependencyCount == 1)
    }

    @Test
    func removingAPathOutsideTheTreeChangesNothing() {
        let root = FileNode.testDirectory(
            path: "/Root",
            children: [.testFile(path: "/Root/a", bytes: 1)]
        )

        #expect(root.removing(path: "/Elsewhere/a") == nil)
        #expect(root.removing(path: "/Root/missing") == nil)
        #expect(root.removing(path: "/Rootish/a") == nil)
    }
}

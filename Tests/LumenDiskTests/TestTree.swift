import Foundation
@testable import LumenDisk

extension FileNode {
    static func testFile(path: String, bytes: Int64, modified: Int64 = 0) -> FileNode {
        let (parentPath, name) = splitPath(path)
        return file(parentPath: parentPath, name: name, byteCount: bytes, lastModified: modified)
    }

    static func testDirectory(
        path: String,
        dependencyKind: DependencyKind? = nil,
        ownBytes: Int64 = 0,
        modified: Int64 = 0,
        children: [FileNode] = []
    ) -> FileNode {
        let (parentPath, name) = splitPath(path)
        return directory(
            parentPath: parentPath,
            name: name,
            ownByteCount: ownBytes,
            ownLastModified: modified,
            dependencyKind: dependencyKind,
            children: children
        )
    }

    func descendant(atPath targetPath: String) -> FileNode? {
        if path == targetPath { return self }
        return children.lazy.compactMap { $0.descendant(atPath: targetPath) }.first
    }
}

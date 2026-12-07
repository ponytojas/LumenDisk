import Foundation

/// A directory while it is being scanned. Exactly one scan worker fills a builder, and
/// the finished tree is frozen into `FileNode` values only after every worker has
/// stopped, which is what makes sharing builders between workers safe.
final class NodeBuilder: @unchecked Sendable {
    let parentPath: String
    let name: String
    /// Stored once so every child can share it as its `parentPath`.
    let path: String
    let ownByteCount: Int64
    let ownLastModified: Int64
    /// Files, which are complete as soon as they are seen.
    var leaves: [FileNode] = []
    var directories: [NodeBuilder] = []
    /// Collapsed dependency folders, which other workers may still be measuring.
    var dependencies: [DependencyBuilder] = []

    init(parentPath: String, name: String, ownByteCount: Int64, ownLastModified: Int64) {
        self.parentPath = parentPath
        self.name = name
        self.path = FileNode.joinedPath(parentPath, name)
        self.ownByteCount = ownByteCount
        self.ownLastModified = ownLastModified
    }

    /// Freezes the subtree, releasing the builders as it goes to keep peak memory down.
    func makeNode() -> FileNode {
        var children = leaves
        leaves = []
        children.reserveCapacity(children.count + directories.count + dependencies.count)
        for dependency in dependencies {
            children.append(dependency.makeNode())
        }
        dependencies = []
        for directory in directories {
            children.append(directory.makeNode())
        }
        directories = []

        return FileNode.directory(
            parentPath: parentPath,
            name: name,
            ownByteCount: ownByteCount,
            ownLastModified: ownLastModified,
            children: children
        )
    }
}

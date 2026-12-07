/// What a folder has and a file does not. It lives apart from `FileNode` so that a
/// file, of which an index holds millions, takes no room for any of it.
final class DirectoryContents: Sendable {
    let dependencyKind: DependencyKind?
    let indexedFileCount: Int
    let indexedDirectoryCount: Int
    let collapsedDependencyCount: Int
    let children: [FileNode]

    init(
        dependencyKind: DependencyKind?,
        indexedFileCount: Int,
        indexedDirectoryCount: Int,
        collapsedDependencyCount: Int,
        children: [FileNode]
    ) {
        self.dependencyKind = dependencyKind
        self.indexedFileCount = indexedFileCount
        self.indexedDirectoryCount = indexedDirectoryCount
        self.collapsedDependencyCount = collapsedDependencyCount
        self.children = children
    }
}

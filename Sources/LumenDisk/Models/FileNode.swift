import Foundation

struct FileNode: Identifiable, Sendable {
    /// Path of the containing directory. Every child of a directory shares one string
    /// buffer, so a multi-million-item index does not store each full path separately.
    let parentPath: String
    let name: String
    let byteCount: Int64
    /// Newest modification time, in seconds since 1970, of this item or anything inside it.
    let lastModified: Int64
    /// Present for a folder, `nil` for a file.
    private let contents: DirectoryContents?

    init(
        parentPath: String,
        name: String,
        byteCount: Int64,
        lastModified: Int64,
        isDirectory: Bool,
        dependencyKind: DependencyKind?,
        indexedFileCount: Int,
        indexedDirectoryCount: Int,
        collapsedDependencyCount: Int,
        children: [FileNode]
    ) {
        self.parentPath = parentPath
        self.name = name
        self.byteCount = byteCount
        self.lastModified = lastModified
        self.contents = isDirectory
            ? DirectoryContents(
                dependencyKind: dependencyKind,
                indexedFileCount: indexedFileCount,
                indexedDirectoryCount: indexedDirectoryCount,
                collapsedDependencyCount: collapsedDependencyCount,
                children: children
            )
            : nil
    }

    var isDirectory: Bool {
        contents != nil
    }

    var dependencyKind: DependencyKind? {
        contents?.dependencyKind
    }

    var indexedFileCount: Int {
        contents?.indexedFileCount ?? 1
    }

    var indexedDirectoryCount: Int {
        contents?.indexedDirectoryCount ?? 0
    }

    var collapsedDependencyCount: Int {
        contents?.collapsedDependencyCount ?? 0
    }

    var children: [FileNode] {
        contents?.children ?? []
    }

    var id: String {
        path
    }

    var path: String {
        FileNode.joinedPath(parentPath, name)
    }

    var itemCount: Int {
        isDirectory ? children.count : 0
    }

    var url: URL {
        URL(filePath: path, directoryHint: isDirectory ? .isDirectory : .notDirectory)
    }

    var lastModifiedDate: Date? {
        lastModified > 0 ? Date(timeIntervalSince1970: TimeInterval(lastModified)) : nil
    }

    var systemImage: String {
        if let dependencyKind {
            dependencyKind.systemImage
        } else if isDirectory {
            children.isEmpty ? "folder" : "folder.fill"
        } else {
            fileSystemImage
        }
    }

    var canNavigate: Bool {
        isDirectory && dependencyKind == nil
    }

    func child(named childName: some StringProtocol) -> FileNode? {
        children.first { $0.name == childName }
    }

    /// The item at `targetPath`, when it is this one or inside it.
    func node(atPath targetPath: String) -> FileNode? {
        if targetPath == path { return self }
        var node = self
        while let childName = FileNode.childName(in: targetPath, below: node.path) {
            guard let child = node.child(named: childName) else { return nil }
            if child.path == targetPath { return child }
            node = child
        }
        return nil
    }

    /// Returns a copy of this tree without the item at `targetPath`, or `nil` when the
    /// path is not inside it. When the path lies inside a collapsed dependency folder,
    /// whose contents are not indexed, that folder shrinks by `unindexedByteCount`.
    func removing(path targetPath: String, unindexedByteCount: Int64 = 0) -> FileNode? {
        guard let childName = FileNode.childName(in: targetPath, below: path),
              let index = children.firstIndex(where: { $0.name == childName })
        else { return nil }

        let child = children[index]
        if child.path == targetPath {
            var updatedChildren = children
            updatedChildren.remove(at: index)
            return replacingChildren(updatedChildren, removed: child, added: nil)
        }

        let updatedChild: FileNode
        if child.canNavigate {
            guard let result = child.removing(
                path: targetPath,
                unindexedByteCount: unindexedByteCount
            ) else { return nil }
            updatedChild = result
        } else if child.dependencyKind != nil, unindexedByteCount > 0 {
            updatedChild = child.withByteCount(max(0, child.byteCount - unindexedByteCount))
        } else {
            return nil
        }

        // The child only ever shrinks, so it can only move towards the end.
        var updatedChildren = children
        updatedChildren.remove(at: index)
        let insertionIndex = updatedChildren[index...].firstIndex {
            FileNode.isOrderedBefore(updatedChild, $0)
        } ?? updatedChildren.endIndex
        updatedChildren.insert(updatedChild, at: insertionIndex)
        return replacingChildren(updatedChildren, removed: child, added: updatedChild)
    }

    static func file(
        parentPath: String,
        name: String,
        byteCount: Int64,
        lastModified: Int64
    ) -> FileNode {
        FileNode(
            parentPath: parentPath,
            name: name,
            byteCount: byteCount,
            lastModified: lastModified,
            isDirectory: false,
            dependencyKind: nil,
            indexedFileCount: 1,
            indexedDirectoryCount: 0,
            collapsedDependencyCount: 0,
            children: []
        )
    }

    static func directory(
        parentPath: String,
        name: String,
        ownByteCount: Int64,
        ownLastModified: Int64 = 0,
        dependencyKind: DependencyKind? = nil,
        children: consuming [FileNode]
    ) -> FileNode {
        children.sort(by: isOrderedBefore)

        var byteCount = ownByteCount
        var lastModified = ownLastModified
        var fileCount = 0
        var directoryCount = 1
        var collapsedCount = dependencyKind == nil ? 0 : 1
        for index in children.indices {
            byteCount += children[index].byteCount
            lastModified = max(lastModified, children[index].lastModified)
            fileCount += children[index].indexedFileCount
            directoryCount += children[index].indexedDirectoryCount
            collapsedCount += children[index].collapsedDependencyCount
        }

        return FileNode(
            parentPath: parentPath,
            name: name,
            byteCount: byteCount,
            lastModified: lastModified,
            isDirectory: true,
            dependencyKind: dependencyKind,
            indexedFileCount: fileCount,
            indexedDirectoryCount: directoryCount,
            collapsedDependencyCount: collapsedCount,
            children: children
        )
    }

    static func joinedPath(_ parentPath: String, _ name: String) -> String {
        if parentPath.isEmpty {
            name
        } else if parentPath == "/" {
            "/\(name)"
        } else {
            "\(parentPath)/\(name)"
        }
    }

    /// Splits an absolute path into the two parts a node stores.
    static func splitPath(_ path: String) -> (parentPath: String, name: String) {
        guard path != "/", let slash = path.lastIndex(of: "/") else { return ("", path) }
        let parentPath = path[..<slash]
        return (
            parentPath.isEmpty ? "/" : String(parentPath),
            String(path[path.index(after: slash)...])
        )
    }

    /// Largest first. Ties use plain string order: most small files share one allocation
    /// size, and a localized comparison there dominated the cost of building the index.
    private static func isOrderedBefore(_ lhs: FileNode, _ rhs: FileNode) -> Bool {
        lhs.byteCount == rhs.byteCount ? lhs.name < rhs.name : lhs.byteCount > rhs.byteCount
    }

    private static func childName(
        in targetPath: String,
        below directoryPath: String
    ) -> Substring? {
        let prefix = directoryPath == "/" ? "/" : "\(directoryPath)/"
        guard targetPath.hasPrefix(prefix) else { return nil }
        let name = targetPath.dropFirst(prefix.count).prefix { $0 != "/" }
        return name.isEmpty ? nil : name
    }

    private func withByteCount(_ byteCount: Int64) -> FileNode {
        FileNode(
            parentPath: parentPath,
            name: name,
            byteCount: byteCount,
            lastModified: lastModified,
            isDirectory: isDirectory,
            dependencyKind: dependencyKind,
            indexedFileCount: indexedFileCount,
            indexedDirectoryCount: indexedDirectoryCount,
            collapsedDependencyCount: collapsedDependencyCount,
            children: children
        )
    }

    private func replacingChildren(
        _ updatedChildren: [FileNode],
        removed: FileNode,
        added: FileNode?
    ) -> FileNode {
        FileNode(
            parentPath: parentPath,
            name: name,
            byteCount: max(0, byteCount - removed.byteCount + (added?.byteCount ?? 0)),
            lastModified: lastModified,
            isDirectory: isDirectory,
            dependencyKind: dependencyKind,
            indexedFileCount: max(
                0,
                indexedFileCount - removed.indexedFileCount + (added?.indexedFileCount ?? 0)
            ),
            indexedDirectoryCount: max(
                0,
                indexedDirectoryCount
                    - removed.indexedDirectoryCount
                    + (added?.indexedDirectoryCount ?? 0)
            ),
            collapsedDependencyCount: max(
                0,
                collapsedDependencyCount
                    - removed.collapsedDependencyCount
                    + (added?.collapsedDependencyCount ?? 0)
            ),
            children: updatedChildren
        )
    }

    private var fileSystemImage: String {
        switch (name as NSString).pathExtension.lowercased() {
        case "jpg", "jpeg", "png", "heic", "gif", "webp", "tiff":
            "photo"
        case "mov", "mp4", "m4v", "avi", "mkv":
            "film"
        case "mp3", "m4a", "wav", "flac", "aac":
            "waveform"
        case "zip", "tar", "gz", "7z", "rar", "dmg", "pkg", "iso":
            "archivebox"
        case "pdf":
            "doc.richtext"
        case "app":
            "app"
        default:
            "doc"
        }
    }
}

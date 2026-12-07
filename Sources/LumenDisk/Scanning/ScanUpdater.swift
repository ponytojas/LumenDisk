import Darwin
import Foundation
import Synchronization

/// Brings an index up to date by reading again only the folders that changed, instead
/// of walking the whole disk.
///
/// Hard links are the one approximation: a full scan counts a file with several names
/// once across the whole tree, while an update can only keep what the previous scan
/// decided for names it already knew, and counts new ones in full.
struct ScanUpdater: Sendable {
    struct Result: Sendable {
        let root: FileNode
        /// Folders that were read again.
        let refreshedDirectoryCount: Int
    }

    /// Beyond this many changed folders a full scan is not slower, and is exact.
    static let maximumChangeCount = 20_000

    /// Updates `root` with what changed since `checkpoint`. Returns `nil` when the
    /// history cannot say what changed, or too much did, and a full scan is needed.
    /// `progress` is called from the thread doing the work, a few times a second.
    func update(
        _ root: FileNode,
        since checkpoint: ScanCheckpoint,
        progress: @escaping @Sendable (ScanUpdateProgress) -> Void = { _ in }
    ) async throws -> Result? {
        let isCancelled = Atomic<Bool>(false)
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                DispatchQueue.global(qos: .userInitiated).async {
                    continuation.resume(with: Swift.Result {
                        guard let changes = history(of: root, since: checkpoint) else {
                            return nil
                        }
                        return try apply(changes, to: root, progress: progress) {
                            isCancelled.load(ordering: .relaxed)
                        }
                    })
                }
            }
        } onCancel: {
            isCancelled.store(true, ordering: .relaxed)
        }
    }

    /// Applies `changes`, whose paths are in the same form as the paths of the tree.
    func apply(
        _ changes: [FileEventHistory.Change],
        to root: FileNode,
        progress: @escaping (ScanUpdateProgress) -> Void = { _ in },
        isCancelled: @escaping () -> Bool = { false }
    ) throws -> Result? {
        guard changes.count <= Self.maximumChangeCount else { return nil }
        let rootPath = root.path
        let prefix = rootPath == "/" ? "/" : rootPath + "/"

        let tree = ChangeTree()
        var changedDirectoryCount = 0
        for change in changes {
            var node = tree
            if change.path != rootPath {
                guard change.path.hasPrefix(prefix) else { continue }
                for name in change.path.dropFirst(prefix.count).split(separator: "/") {
                    node = node.child(named: String(name))
                }
            }
            if !node.isChanged { changedDirectoryCount += 1 }
            node.mark(isRecursive: change.isRecursive)
        }
        // Everything may have changed: that is a full scan.
        guard !tree.isRecursive else { return nil }
        guard tree.isChanged || !tree.children.isEmpty else {
            return Result(root: root, refreshedDirectoryCount: 0)
        }

        var metadata = stat()
        guard stat(rootPath, &metadata) == 0 else { return nil }
        var run = Run(
            rootPath: rootPath,
            changedDirectoryCount: changedDirectoryCount,
            isCancelled: isCancelled,
            progress: progress
        )
        run.report(path: rootPath, always: true)
        guard let updated = try run.updated(root, tree) else { return nil }
        return Result(root: updated, refreshedDirectoryCount: run.refreshedDirectoryCount)
    }

    /// The changed folders, with paths rewritten to the form the tree uses: macOS
    /// reports them with symbolic links resolved.
    private func history(
        of root: FileNode,
        since checkpoint: ScanCheckpoint
    ) -> [FileEventHistory.Change]? {
        let rootPath = root.path
        guard let resolved = realpath(rootPath, nil) else { return nil }
        defer { free(resolved) }
        let realRootPath = String(cString: resolved)

        guard let changes = FileEventHistory.changes(under: realRootPath, since: checkpoint)
        else { return nil }
        return changes.map { change in
            var path = change.path
            // Events on the startup disk can name its data volume instead of `/`.
            let dataVolume = "/System/Volumes/Data"
            if rootPath == "/", path.hasPrefix(dataVolume + "/") {
                path.removeFirst(dataVolume.count)
            }
            if realRootPath != rootPath, path == realRootPath || path.hasPrefix(realRootPath + "/") {
                path = rootPath + path.dropFirst(realRootPath.count)
            }
            return FileEventHistory.Change(path: path, isRecursive: change.isRecursive)
        }
    }
}

/// The changed folders arranged as the tree they belong to, so one pass over the index
/// visits only the branches that lead to a change.
private final class ChangeTree {
    private(set) var children: [String: ChangeTree] = [:]
    /// Something directly inside this folder changed.
    private(set) var isChanged = false
    /// Anything below this folder may have changed.
    private(set) var isRecursive = false

    func child(named name: String) -> ChangeTree {
        if let child = children[name] { return child }
        let child = ChangeTree()
        children[name] = child
        return child
    }

    func mark(isRecursive: Bool) {
        isChanged = true
        self.isRecursive = self.isRecursive || isRecursive
    }
}

private struct Run {
    let rootPath: String
    let changedDirectoryCount: Int
    let isCancelled: () -> Bool
    let progress: (ScanUpdateProgress) -> Void
    let reader = DirectoryReader()
    var refreshedDirectoryCount = 0
    var lastReport = ContinuousClock.now

    /// Says how far the update has got: at most twenty times a second, since a folder
    /// can take less than a millisecond to read.
    mutating func report(path: String, always: Bool = false) {
        let now = ContinuousClock.now
        guard always || now - lastReport >= .milliseconds(50) else { return }
        lastReport = now
        progress(
            ScanUpdateProgress(
                changedDirectoryCount: changedDirectoryCount,
                refreshedDirectoryCount: refreshedDirectoryCount,
                currentPath: path
            )
        )
    }

    /// The up-to-date version of the folder `node`, or `nil` when it no longer exists.
    mutating func updated(_ node: FileNode, _ changes: ChangeTree) throws -> FileNode? {
        if isCancelled() { throw CancellationError() }
        if changes.isRecursive {
            return scanned(parentPath: node.parentPath, name: node.name)
        }

        // A change below a name this folder does not have as a folder means the folder
        // itself gained or lost something, even if no event said so.
        let needsListing = changes.isChanged || changes.children.keys.contains { name in
            node.child(named: name)?.isDirectory != true
        }
        if needsListing {
            return try listed(node, changes)
        }

        var metadata = stat()
        guard lstat(node.path, &metadata) == 0, metadata.st_mode & S_IFMT == S_IFDIR else {
            return nil
        }
        var children = node.children
        for (name, childChanges) in changes.children {
            guard let index = children.firstIndex(where: { $0.name == name }) else { continue }
            if let replacement = try refreshed(children[index], childChanges) {
                children[index] = replacement
            } else {
                children.remove(at: index)
            }
        }
        return directory(like: node, metadata: metadata, children: children)
    }

    /// Reads the folder's own entries again, keeping the subfolders nothing changed in.
    private mutating func listed(_ node: FileNode, _ changes: ChangeTree) throws -> FileNode? {
        var ownMetadata = stat()
        guard lstat(node.path, &ownMetadata) == 0, ownMetadata.st_mode & S_IFMT == S_IFDIR else {
            return nil
        }
        // Collected first: reading a subfolder below needs the reader again.
        var entries: [DirectoryEntry] = []
        guard reader.read(path: node.path, body: { entries.append($0) }) else { return nil }

        let previous = Dictionary(node.children.map { ($0.name, $0) }) { first, _ in first }
        var children: [FileNode] = []
        children.reserveCapacity(entries.count)
        refreshedDirectoryCount += 1
        report(path: node.path)

        for entry in entries where !entry.isUnreadable {
            if isCancelled() { throw CancellationError() }
            let name = entry.name

            switch entry.kind {
            case .directory:
                if entry.isMountPoint
                    || ScanExclusionPolicy.shouldOmitDirectory(named: name)
                    || StartupDiskScanPolicy.shouldOmit(
                        path: FileNode.joinedPath(node.path, name),
                        scanRootPath: rootPath
                    ) {
                    continue
                }
                if let known = previous[name], known.isDirectory {
                    if let childChanges = changes.children[name] {
                        if let child = try refreshed(known, childChanges) {
                            children.append(child)
                        }
                    } else {
                        children.append(known)
                    }
                } else if let child = scanned(parentPath: node.path, name: name) {
                    children.append(child)
                }

            case .symbolicLink:
                break

            case .file:
                var byteCount = entry.allocatedByteCount
                if entry.linkCount > 1, let known = previous[name], !known.isDirectory {
                    byteCount = known.byteCount
                }
                children.append(
                    .file(
                        parentPath: node.path,
                        name: name,
                        byteCount: byteCount,
                        lastModified: name == ".DS_Store" ? 0 : entry.lastModified
                    )
                )
            }
        }

        return directory(like: node, metadata: ownMetadata, children: children)
    }

    /// The up-to-date version of a subfolder that has changes somewhere inside it.
    private mutating func refreshed(_ child: FileNode, _ changes: ChangeTree) throws -> FileNode? {
        guard child.isDirectory else { return child }
        if child.dependencyKind != nil {
            // Collapsed folders are measured, not indexed, so measure again.
            return scanned(parentPath: child.parentPath, name: child.name)
        }
        return try updated(child, changes)
    }

    /// A folder read from scratch: measured when it is a dependency folder, indexed
    /// otherwise. Returns `nil` when it cannot be read.
    private mutating func scanned(parentPath: String, name: String) -> FileNode? {
        refreshedDirectoryCount += 1
        let path = FileNode.joinedPath(parentPath, name)
        let url = URL(filePath: path, directoryHint: .isDirectory)
        report(path: path)

        // The folder being updated as a whole is never collapsed, like a scan's root.
        if path != rootPath, let kind = DependencyKind.classify(directoryName: name) {
            guard let size = try? DependencyFolderSizer().measure(at: url, isCancelled: isCancelled)
            else { return nil }
            return .directory(
                parentPath: parentPath,
                name: name,
                ownByteCount: size.byteCount,
                ownLastModified: size.lastModified,
                dependencyKind: kind,
                children: []
            )
        }
        return try? DiskScanner().scanBlocking(url: url)
    }

    private func directory(like node: FileNode, metadata: stat, children: [FileNode]) -> FileNode {
        .directory(
            parentPath: node.parentPath,
            name: node.name,
            ownByteCount: max(0, Int64(metadata.st_blocks) * 512),
            ownLastModified: Int64(metadata.st_mtimespec.tv_sec),
            children: children
        )
    }
}

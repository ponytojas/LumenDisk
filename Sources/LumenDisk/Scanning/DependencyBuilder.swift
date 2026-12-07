import Foundation
import Synchronization

/// A collapsed dependency folder while it is being measured. Its folders are shared
/// out among the scan workers like any others, so several may add to it at once.
final class DependencyBuilder: Sendable {
    let parentPath: String
    let name: String
    let kind: DependencyKind
    private let byteCount: Atomic<Int64>
    private let lastModified = Atomic<Int64>(0)

    /// - Parameter ownByteCount: What the folder itself takes, without its contents.
    init(parentPath: String, name: String, kind: DependencyKind, ownByteCount: Int64) {
        self.parentPath = parentPath
        self.name = name
        self.kind = kind
        byteCount = Atomic(ownByteCount)
    }

    var path: String {
        FileNode.joinedPath(parentPath, name)
    }

    /// Adds what one of the folders inside holds, and the newest change among its files.
    func add(byteCount addedByteCount: Int64, lastModified newest: Int64) {
        byteCount.add(addedByteCount, ordering: .relaxed)
        var current = lastModified.load(ordering: .relaxed)
        while newest > current {
            let (exchanged, original) = lastModified.compareExchange(
                expected: current,
                desired: newest,
                ordering: .relaxed
            )
            if exchanged { break }
            current = original
        }
    }

    /// The folder as a leaf of the index. Call it once every worker has stopped.
    func makeNode() -> FileNode {
        .directory(
            parentPath: parentPath,
            name: name,
            ownByteCount: byteCount.load(ordering: .relaxed),
            ownLastModified: lastModified.load(ordering: .relaxed),
            dependencyKind: kind,
            children: []
        )
    }
}

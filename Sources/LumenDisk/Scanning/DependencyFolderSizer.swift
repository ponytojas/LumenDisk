import Darwin
import Foundation

/// Measures a folder without indexing what is inside it.
struct DependencyFolderSizer {
    /// - Parameter reader: The caller's reader, when it has one that is not in the
    ///   middle of a listing; otherwise the measurement makes its own.
    func measure(
        at url: URL,
        hardLinks: HardLinkRegistry = HardLinkRegistry(),
        reader: DirectoryReader? = nil,
        isCancelled: () -> Bool = { Task.isCancelled },
        progress: (Int64) -> Void = { _ in }
    ) throws -> DependencySizeResult {
        var metadata = stat()
        guard lstat(url.path, &metadata) == 0, metadata.st_mode & S_IFMT == S_IFDIR else {
            throw ScanFailure.cannotEnumerate(url)
        }

        let reader = reader ?? DirectoryReader()
        var byteCount = max(0, Int64(metadata.st_blocks) * 512)
        var lastModified: Int64 = 0
        var inaccessibleCount = 0
        var visitedEntryCount = 0
        var nextReport = 4_096
        var pending = [url.path]

        while let path = pending.popLast() {
            if isCancelled() { throw CancellationError() }

            let wasRead = reader.read(path: path) { entry in
                visitedEntryCount += 1
                if entry.isUnreadable {
                    inaccessibleCount += 1
                    return
                }
                switch entry.kind {
                case .directory:
                    // Another volume mounted inside is not part of the folder.
                    if entry.isMountPoint || ScanExclusionPolicy.shouldOmitDirectory(named: entry.name) {
                        return
                    }
                    byteCount += entry.allocatedByteCount
                    pending.append(FileNode.joinedPath(path, entry.name))
                case .symbolicLink:
                    break
                case .file:
                    byteCount += hardLinks.uniqueAllocatedByteCount(of: entry)
                    lastModified = max(lastModified, entry.lastModified)
                }
            }
            if !wasRead {
                inaccessibleCount += 1
            }

            if visitedEntryCount >= nextReport {
                nextReport = visitedEntryCount + 4_096
                progress(byteCount)
            }
        }

        progress(byteCount)
        return DependencySizeResult(
            byteCount: byteCount,
            inaccessibleCount: inaccessibleCount,
            lastModified: lastModified
        )
    }
}

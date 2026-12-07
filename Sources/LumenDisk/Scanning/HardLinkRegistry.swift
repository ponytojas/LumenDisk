import Darwin
import Synchronization

/// Counts each hard-linked file once across the whole scan, including inside collapsed
/// dependency folders: package managers such as pnpm hard-link the same store into
/// every project.
final class HardLinkRegistry: Sendable {
    private let identities = Mutex<Set<FileIdentity>>([])

    /// The entry's allocated size, or zero when another name of the same file has
    /// already been counted.
    func uniqueAllocatedByteCount(of entry: DirectoryEntry) -> Int64 {
        guard entry.linkCount > 1 else { return entry.allocatedByteCount }

        let identity = FileIdentity(device: UInt64(UInt32(bitPattern: entry.device)), inode: entry.fileID)
        return identities.withLock { identities in
            identities.insert(identity).inserted ? entry.allocatedByteCount : 0
        }
    }
}

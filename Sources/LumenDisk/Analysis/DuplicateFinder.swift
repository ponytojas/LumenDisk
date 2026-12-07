import CryptoKit
import Darwin
import Foundation
import Synchronization

/// Finds files with identical contents among those a scan indexed.
///
/// Only files a person keeps are compared: hidden folders, `~/Library`, app bundles, and
/// dependency folders are left out, because removing one of two identical files there
/// breaks whatever owns them. Two names for one file (hard links) are not duplicates.
/// Files copied with APFS cloning share their storage: they are told apart from real
/// copies, and a group made only of clones of one file wastes nothing and is left out.
struct DuplicateFinder: Sendable {
    struct Progress: Sendable, Equatable {
        var checkedByteCount: Int64 = 0
        var totalByteCount: Int64 = 0

        var fraction: Double {
            totalByteCount > 0 ? min(1, Double(checkedByteCount) / Double(totalByteCount)) : 0
        }
    }

    static let defaultMinimumByteCount: Int64 = 1_048_576
    private static let partialByteCount = 65_536
    private static let chunkByteCount = 1_048_576

    let homePath: String
    var minimumByteCount = Self.defaultMinimumByteCount

    /// The files worth comparing: big enough, and in a place a person manages.
    func candidates(in root: FileNode) -> [DuplicateFile] {
        var files: [DuplicateFile] = []

        func visit(_ node: FileNode) {
            for child in node.children {
                // Sorted by size: nothing after this is big enough, or holds anything that is.
                if child.byteCount < minimumByteCount { break }
                if !child.isDirectory {
                    files.append(
                        DuplicateFile(
                            path: child.path,
                            byteCount: child.byteCount,
                            lastModified: child.lastModified
                        )
                    )
                } else if child.canNavigate, !child.name.hasPrefix("."),
                          UserContentPolicy.shouldDescend(into: child, parent: node, homePath: homePath) {
                    visit(child)
                }
            }
        }

        visit(root)
        return files
    }

    /// Groups of identical files, the ones that waste most space first. Reads the files,
    /// so it takes a while; returns nothing once `isCancelled` turns true.
    func duplicates(
        in root: FileNode,
        isCancelled: @escaping @Sendable () -> Bool = { false },
        progress: @escaping @Sendable (Progress) -> Void = { _ in }
    ) -> [DuplicateGroup] {
        // Same length first: it costs one `stat` per file and rules out almost everything.
        var bySize: [Int64: [Entry]] = [:]
        var seen: Set<FileIdentity> = []
        for file in candidates(in: root).sorted(by: { $0.path < $1.path }) {
            var metadata = stat()
            guard lstat(file.path, &metadata) == 0, metadata.st_mode & S_IFMT == S_IFREG,
                  seen.insert(
                      FileIdentity(device: UInt64(metadata.st_dev), inode: UInt64(metadata.st_ino))
                  ).inserted
            else { continue }
            // As the file is now, which is what gets compared: the scan may be older.
            var file = file
            file.length = Int64(metadata.st_size)
            file.lastModified = Int64(metadata.st_mtimespec.tv_sec)
            bySize[file.length, default: []].append(Entry(file: file, size: file.length))
        }
        let sameSize = bySize.values.filter { $0.count > 1 }.flatMap(\.self)

        let state = Mutex(Progress(totalByteCount: sameSize.reduce(0) { $0 + $1.size }))
        let advance: @Sendable (Int64) -> Void = { byteCount in
            progress(state.withLock { state in
                state.checkedByteCount += byteCount
                return state
            })
        }

        // Then the first block, which tells most same-length files apart cheaply.
        let sameStart = grouped(sameSize, isCancelled: isCancelled) { entry in
            Self.digest(ofFileAt: entry.file.path, limit: Self.partialByteCount, isCancelled: isCancelled) { _ in }
                .map { "\(entry.size):\($0)" }
        } dropped: { entry in
            advance(entry.size)
        }

        // Only what is still indistinguishable is read in full.
        let identical = grouped(sameStart.values.flatMap(\.self), isCancelled: isCancelled) { entry in
            Self.digest(ofFileAt: entry.file.path, limit: nil, isCancelled: isCancelled, read: advance)
        } dropped: { _ in }

        guard !isCancelled() else { return [] }
        return identical
            .map { entries in
                DuplicateGroup(
                    id: entries.key,
                    // The copy with the shortest path is the likeliest original.
                    files: entries.value
                        .map { entry in
                            var file = entry.file
                            file.cloneID = CloneIdentity.read(path: file.path)
                            return file
                        }
                        .sorted { ($0.path.count, $0.path) < ($1.path.count, $1.path) }
                )
            }
            .filter { $0.reclaimableByteCount > 0 }
            .sorted { ($0.reclaimableByteCount, $1.id) > ($1.reclaimableByteCount, $0.id) }
    }

    private struct Entry: Sendable {
        let file: DuplicateFile
        /// The file's length, which unlike the space it takes is the same for every copy.
        let size: Int64
    }

    /// Splits `entries` by `key`, keeping only keys that more than one entry has.
    private func grouped(
        _ entries: [Entry],
        isCancelled: @escaping @Sendable () -> Bool,
        key: @escaping @Sendable (Entry) -> String?,
        dropped: (Entry) -> Void
    ) -> [String: [Entry]] {
        let groups = Mutex<[String: [Entry]]>([:])
        DispatchQueue.concurrentPerform(iterations: entries.count) { index in
            guard !isCancelled(), let key = key(entries[index]) else { return }
            groups.withLock { $0[key, default: []].append(entries[index]) }
        }
        var result: [String: [Entry]] = [:]
        for (key, group) in groups.withLock({ $0 }) {
            if group.count > 1 {
                result[key] = group
            } else {
                group.forEach(dropped)
            }
        }
        return result
    }

    /// SHA-256 of the file, or of its first `limit` bytes.
    private static func digest(
        ofFileAt path: String,
        limit: Int?,
        isCancelled: () -> Bool,
        read: (Int64) -> Void
    ) -> String? {
        guard let handle = FileHandle(forReadingAtPath: path) else { return nil }
        defer { try? handle.close() }

        var hasher = SHA256()
        var remaining = limit ?? Int.max
        while remaining > 0 {
            if isCancelled() { return nil }
            guard let chunk = try? handle.read(upToCount: min(remaining, chunkByteCount)),
                  !chunk.isEmpty
            else { break }
            hasher.update(data: chunk)
            remaining -= chunk.count
            read(Int64(chunk.count))
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }
}

import Foundation

/// Files whose contents are byte for byte the same.
struct DuplicateGroup: Identifiable, Equatable, Sendable {
    /// The digest of the shared contents.
    let id: String
    var files: [DuplicateFile]

    /// What removing every copy but the first would free.
    var reclaimableByteCount: Int64 {
        freedByteCount(removing: Set(files.dropFirst().map(\.path)))
    }

    /// What removing the copies at `paths` would free. Clones share one storage, which
    /// is only freed when the last of them goes.
    func freedByteCount(removing paths: Set<String>) -> Int64 {
        var keptCloneIDs: Set<UInt64> = []
        for file in files where !paths.contains(file.path) {
            if let cloneID = file.cloneID {
                keptCloneIDs.insert(cloneID)
            }
        }

        var freedCloneIDs: Set<UInt64> = []
        var byteCount: Int64 = 0
        for file in files where paths.contains(file.path) {
            if let cloneID = file.cloneID {
                guard !keptCloneIDs.contains(cloneID), freedCloneIDs.insert(cloneID).inserted else { continue }
            }
            byteCount += file.byteCount
        }
        return byteCount
    }

    /// Whether another copy of the group is a clone of this one.
    func sharesStorage(_ file: DuplicateFile) -> Bool {
        guard let cloneID = file.cloneID else { return false }
        return files.contains { $0.path != file.path && $0.cloneID == cloneID }
    }

    var byteCountPerCopy: Int64 {
        files.first?.byteCount ?? 0
    }
}

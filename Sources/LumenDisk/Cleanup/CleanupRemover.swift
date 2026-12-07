import Foundation

/// Carries out the removal a candidate asks for. With `FileRecycler`, the only place
/// Lumen removes anything.
struct CleanupRemover: Sendable {
    enum Outcome: Sendable {
        case movedToBin
        case deleted
    }

    let homePath: String
    /// Deletes caches and logs outright instead of moving them to the Bin.
    var deletesCachesDirectly = false

    func remove(_ candidate: CleanupCandidate) async throws -> Outcome {
        switch candidate.removal {
        case .moveToBin:
            guard Self.isPlausibleTarget(candidate.path, homePath: homePath) else {
                throw CocoaError(.fileWriteNoPermission)
            }
            if deletesCachesDirectly, candidate.category.isRegenerable {
                try await inBackground {
                    try FileManager.default.removeItem(atPath: candidate.path)
                }
                return .deleted
            }
            try await FileRecycler.moveToBin(candidate.url)
            for path in candidate.companionPaths
            where Self.isPlausibleTarget(path, homePath: homePath) {
                // A leftover record is harmless, so failing here does not fail the item.
                try? await FileRecycler.moveToBin(URL(filePath: path))
            }
            return .movedToBin

        case .emptyBin:
            let bin = BinInspector(homePath: homePath)
            try await perform { bin.empty() == 0 }

        case let .deleteSimulator(udid):
            guard UUID(uuidString: udid) != nil,
                  let simctl = DeveloperTools.executable(named: "simctl")
            else { throw CocoaError(.fileNoSuchFile) }
            try await perform {
                ProcessRunner.run(simctl, arguments: ["delete", udid], timeout: 120)?.status == 0
            }

        case let .pruneDocker(resource):
            guard let docker = DockerInspector.locate(homePath: homePath) else {
                throw CocoaError(.fileNoSuchFile)
            }
            try await perform { docker.prune(resource) }

        case let .deleteSnapshot(date):
            try await perform { SnapshotInspector.delete(stamp: date) }

        case let .deleteBranch(repository, name):
            guard let git = GitInspector.locate() else { throw CocoaError(.fileNoSuchFile) }
            try await perform {
                GitMaintenance(inspector: git).deleteMergedBranch(named: name, inRepository: repository)
            }
        }
        return .deleted
    }

    /// A last guard against a bug upstream: nothing shallow, such as a home folder or a
    /// volume, is ever removed.
    static func isPlausibleTarget(_ path: String, homePath: String) -> Bool {
        path.hasPrefix("/")
            && !path.contains("/../")
            && path.split(separator: "/").count >= 4
            && path != homePath
    }

    private func perform(_ work: @escaping @Sendable () -> Bool) async throws {
        let succeeded = try await inBackground(work)
        if !succeeded { throw CocoaError(.fileWriteUnknown) }
    }

    /// Commands and deletions block, so they stay off Swift's cooperative pool.
    private func inBackground<T: Sendable>(
        _ work: @escaping @Sendable () throws -> T
    ) async throws -> T {
        try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                continuation.resume(with: Result { try work() })
            }
        }
    }
}

import Foundation
import Synchronization

/// Gathers cleanup suggestions: caches at known locations, measured on disk, plus build
/// artifacts and worktrees found in the current scan. It only reads.
struct CleanupScanner: Sendable {
    /// Anything used more recently than this is listed but not selected.
    static let recentActivityInterval: TimeInterval = 7 * 86_400
    static let minimumCacheByteCount: Int64 = 10 * 1_048_576
    static let minimumLogByteCount: Int64 = 1_048_576

    let homePath: String
    let runningBundleIdentifiers: Set<String>
    var now = Date()

    /// Everything that does not depend on a scan: caches and logs at known locations,
    /// Xcode's leftovers, Docker, local snapshots, and the Bin.
    func knownLocationCandidates() async -> [CleanupCandidate] {
        await inBackground {
            measure(developerCacheRequests() + appCacheRequests() + logRequests())
                + XcodeCleanupSource(homePath: homePath).candidates()
                + dockerCandidates()
                + snapshotCandidates()
                + binCandidates()
        }
    }

    /// Build artifacts, worktrees, and merged branches found in a scan.
    func candidates(in root: FileNode) async -> [CleanupCandidate] {
        await inBackground {
            let findings = CleanupTreeAnalyzer(homePath: homePath).findings(in: root)
            let git = GitInspector.locate()
            return artifactCandidates(findings.artifacts, git: git)
                + worktreeCandidates(findings, git: git)
                + branchCandidates(inRepositories: findings.repositories, git: git)
        }
    }

    /// The work blocks on the filesystem and on Git, so it stays off Swift's cooperative pool.
    private func inBackground<T: Sendable>(_ work: @escaping @Sendable () -> T) async -> T {
        await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                continuation.resume(returning: work())
            }
        }
    }

    // MARK: - Known locations

    private struct MeasureRequest {
        let path: String
        let category: CleanupCategory
        let title: String
        let detail: String
        let minimumByteCount: Int64
        let isRecommended: Bool
        var note: CleanupNote?
    }

    private func developerCacheRequests() -> [MeasureRequest] {
        KnownCacheLocation.developerCaches.map { location in
            MeasureRequest(
                path: FileNode.joinedPath(homePath, location.relativePath),
                category: .developerCaches,
                title: location.title,
                detail: location.detail,
                minimumByteCount: Self.minimumLogByteCount,
                isRecommended: true
            )
        }
    }

    private func appCacheRequests() -> [MeasureRequest] {
        let cachesPath = FileNode.joinedPath(homePath, "Library/Caches")
        let developerCacheNames = Set(
            KnownCacheLocation.developerCaches.compactMap { location -> String? in
                let components = location.relativePath.split(separator: "/")
                guard components.starts(with: ["Library", "Caches"]), components.count > 2
                else { return nil }
                return String(components[2])
            }
        )
        let names = (try? FileManager.default.contentsOfDirectory(atPath: cachesPath)) ?? []

        return names.compactMap { name in
            // Apple's own caches belong to the system; several are protected anyway.
            guard !name.hasPrefix("com.apple."), !name.hasPrefix("."),
                  !developerCacheNames.contains(name)
            else { return nil }

            let isRunning = runningBundleIdentifiers.contains(name)
            return MeasureRequest(
                path: FileNode.joinedPath(cachesPath, name),
                category: .appCaches,
                title: name,
                detail: "~/Library/Caches",
                minimumByteCount: Self.minimumCacheByteCount,
                isRecommended: false,
                note: isRunning ? .caution(String(localized: "App is open"), String(localized: "Quit the app before removing its cache.")) : nil
            )
        }
    }

    private func logRequests() -> [MeasureRequest] {
        let logsPath = FileNode.joinedPath(homePath, "Library/Logs")
        let names = (try? FileManager.default.contentsOfDirectory(atPath: logsPath)) ?? []
        return names.compactMap { name in
            guard !name.hasPrefix(".") else { return nil }
            return MeasureRequest(
                path: FileNode.joinedPath(logsPath, name),
                category: .logs,
                title: name,
                detail: "~/Library/Logs",
                minimumByteCount: Self.minimumLogByteCount,
                isRecommended: false
            )
        }
    }

    private func measure(_ requests: [MeasureRequest]) -> [CleanupCandidate] {
        let results = Mutex<[CleanupCandidate]>([])

        DispatchQueue.concurrentPerform(iterations: requests.count) { index in
            let request = requests[index]
            guard let measurement = DiskMeasurement.measure(path: request.path),
                  measurement.byteCount >= request.minimumByteCount
            else { return }

            let candidate = CleanupCandidate(
                path: request.path,
                category: request.category,
                title: request.title,
                detail: request.detail,
                byteCount: measurement.byteCount,
                lastModified: measurement.lastModified,
                isRecommended: request.isRecommended && request.note == nil,
                notes: request.note.map { [$0] } ?? []
            )
            results.withLock { $0.append(candidate) }
        }
        return results.withLock { $0 }
    }

    // MARK: - Docker, snapshots, Bin

    private func dockerCandidates() -> [CleanupCandidate] {
        guard !runningBundleIdentifiers.isDisjoint(with: DockerInspector.engineBundleIdentifiers),
              let docker = DockerInspector.locate(homePath: homePath),
              let usage = docker.usage()
        else { return [] }

        return usage.compactMap { usage in
            guard usage.reclaimableByteCount >= Self.minimumCacheByteCount else { return nil }
            var notes = [XcodeCleanupSource.permanentNote]
            if usage.resource.mayHoldData {
                notes.insert(
                    .caution(String(localized: "May hold data"), String(localized: "Databases and files written inside are deleted with it.")),
                    at: 0
                )
            }
            return CleanupCandidate(
                id: "docker:\(usage.resource.rawValue)",
                path: docker.executable.path,
                category: .docker,
                title: usage.resource.title,
                detail: usage.resource.detail,
                byteCount: usage.reclaimableByteCount,
                lastModified: 0,
                isRecommended: false,
                notes: notes,
                removal: .pruneDocker(usage.resource)
            )
        }
    }

    private func snapshotCandidates() -> [CleanupCandidate] {
        SnapshotInspector.snapshotDates().compactMap { stamp in
            guard let date = SnapshotInspector.date(fromStamp: stamp) else { return nil }
            return CleanupCandidate(
                id: "snapshot:\(stamp)",
                path: "/",
                category: .snapshots,
                title: String(localized: "Snapshot from \(date.formatted(date: .abbreviated, time: .shortened))"),
                detail: String(localized: "macOS does not report how much space a snapshot holds."),
                byteCount: 0,
                lastModified: Int64(date.timeIntervalSince1970),
                isRecommended: false,
                notes: [XcodeCleanupSource.permanentNote],
                removal: .deleteSnapshot(date: stamp)
            )
        }
    }

    /// The Bin on its own, to measure it again after something was moved there.
    func binCandidates() async -> [CleanupCandidate] {
        await inBackground { binCandidates() }
    }

    private func binCandidates() -> [CleanupCandidate] {
        let bin = BinInspector(homePath: homePath)
        guard let contents = bin.contents(), contents.byteCount >= Self.minimumLogByteCount
        else { return [] }
        return [
            CleanupCandidate(
                id: "bin",
                path: bin.path,
                category: .bin,
                title: contents.itemCount == 1
                    ? String(localized: "1 item in the Bin")
                    : String(localized: "\(contents.itemCount) items in the Bin"),
                detail: String(localized: "Emptying the Bin deletes them."),
                byteCount: contents.byteCount,
                lastModified: 0,
                isRecommended: false,
                notes: [XcodeCleanupSource.permanentNote],
                removal: .emptyBin
            )
        ]
    }

    // MARK: - Findings from the scan

    private func artifactCandidates(
        _ artifacts: [CleanupTreeAnalyzer.Artifact],
        git: GitInspector?
    ) -> [CleanupCandidate] {
        let byRepository = Dictionary(grouping: artifacts) { $0.repositoryPath ?? "" }
        let repositories = byRepository.keys.filter { !$0.isEmpty }
        let ignoredByRepository = Mutex<[String: Set<String>]>([:])

        if let git {
            DispatchQueue.concurrentPerform(iterations: repositories.count) { index in
                let repository = repositories[index]
                let paths = byRepository[repository, default: []].map(\.path)
                if let ignored = git.ignoredPaths(among: paths, inRepository: repository) {
                    ignoredByRepository.withLock { $0[repository] = ignored }
                }
            }
        }
        let ignored = ignoredByRepository.withLock { $0 }

        return artifacts.map { artifact in
            let isIgnored = artifact.repositoryPath.flatMap { ignored[$0] }?.contains(artifact.path)
            let isRecent = isRecent(artifact.projectLastModified)

            var notes: [CleanupNote] = []
            if isIgnored == false {
                notes.append(.caution(
                    String(localized: "Not ignored by Git"),
                    String(localized: "Git does not ignore this folder, so it may be part of the project.")
                ))
            } else if isIgnored == nil, artifact.rule.needsGitConfirmation {
                notes.append(.neutral(
                    String(localized: "Unconfirmed"),
                    String(localized: "Folders with this name are sometimes kept in the project, and Git could not confirm that this one is build output.")
                ))
            }
            if isRecent {
                notes.append(.caution(String(localized: "Used this week"), String(localized: "This project changed in the last 7 days.")))
            }

            return CleanupCandidate(
                path: artifact.path,
                category: .projectArtifacts,
                title: artifact.name,
                detail: "\(artifact.rule.title) · \(abbreviated(artifact.projectPath))",
                byteCount: artifact.byteCount,
                lastModified: artifact.projectLastModified,
                isRecommended: notes.isEmpty,
                notes: notes
            )
        }
    }

    private func worktreeCandidates(
        _ findings: CleanupTreeAnalyzer.Findings,
        git: GitInspector?
    ) -> [CleanupCandidate] {
        // Worktrees inside the scan are already measured. A repository's own registry
        // adds the ones that live elsewhere, such as in a sibling folder.
        var checkouts = findings.linkedCheckouts
        var knownPaths = Set(checkouts.map(\.path))
        for repository in findings.repositoriesWithWorktrees {
            for path in GitInspector.registeredWorktreePaths(inRepository: repository)
            where knownPaths.insert(path).inserted {
                checkouts.append(
                    CleanupTreeAnalyzer.LinkedCheckout(
                        path: path,
                        name: FileNode.splitPath(path).name,
                        byteCount: -1,
                        lastModified: 0
                    )
                )
            }
        }

        let allCheckouts = checkouts
        let results = Mutex<[CleanupCandidate]>([])
        DispatchQueue.concurrentPerform(iterations: allCheckouts.count) { index in
            if let candidate = worktreeCandidate(allCheckouts[index], git: git) {
                results.withLock { $0.append(candidate) }
            }
        }
        return results.withLock { $0 }
    }

    private func worktreeCandidate(
        _ checkout: CleanupTreeAnalyzer.LinkedCheckout,
        git: GitInspector?
    ) -> CleanupCandidate? {
        guard let worktree = GitInspector.linkedWorktree(at: checkout.path) else { return nil }

        var byteCount = checkout.byteCount
        var lastModified = checkout.lastModified
        if byteCount < 0 {
            guard let measurement = DiskMeasurement.measure(path: checkout.path) else { return nil }
            (byteCount, lastModified) = measurement
        }

        var notes: [CleanupNote] = []
        var secondaryDetail: String?
        if worktree.isOrphaned {
            notes.append(.neutral(
                String(localized: "Repository missing"),
                String(localized: "The repository this worktree belonged to no longer exists, so Git cannot use it.")
            ))
        } else if let status = git?.status(ofWorktreeAt: checkout.path, branch: worktree.branch) {
            notes += Self.notes(for: status)
            if let subject = status.lastCommitSubject, let date = status.lastCommitDate {
                let age = date.formatted(.relative(presentation: .named))
                secondaryDetail = String(localized: "Last commit \(age): \(subject)")
            }
        } else {
            notes.append(.caution(
                String(localized: "Not checked"),
                String(localized: "Git could not be asked whether this worktree has uncommitted changes.")
            ))
        }
        if worktree.isLocked {
            notes.append(.caution(
                String(localized: "Locked"),
                String(localized: "Someone locked this worktree to keep it from being removed.")
            ))
        }

        var candidate = CleanupCandidate(
            path: checkout.path,
            category: .worktrees,
            title: checkout.name,
            detail: "\(worktree.branch ?? String(localized: "No branch")) · \(abbreviated(checkout.path))",
            secondaryDetail: secondaryDetail,
            group: abbreviated(worktree.repositoryPath),
            byteCount: byteCount,
            lastModified: lastModified,
            // Whether a worktree is finished is not something Lumen can know.
            isRecommended: false,
            notes: notes
        )
        // The repository's record of the worktree goes with it, which is what
        // `git worktree prune` would do, and comes back with it from the Bin.
        if !worktree.isOrphaned, worktree.gitDirectory.contains("/.git/worktrees/") {
            candidate.companionPaths = [worktree.gitDirectory]
        }
        return candidate
    }

    private func branchCandidates(
        inRepositories repositories: [String],
        git: GitInspector?
    ) -> [CleanupCandidate] {
        guard let git else { return [] }
        let results = Mutex<[CleanupCandidate]>([])
        DispatchQueue.concurrentPerform(iterations: repositories.count) { index in
            let repository = repositories[index]
            let candidates = git.mergedBranches(inRepository: repository).map { branch in
                CleanupCandidate(
                    id: "branch:\(repository):\(branch.name)",
                    path: repository,
                    category: .branches,
                    title: branch.name,
                    detail: String(localized: "Every commit is in \(branch.mainBranch)"),
                    group: abbreviated(repository),
                    byteCount: 0,
                    lastModified: Int64(branch.lastCommitDate?.timeIntervalSince1970 ?? 0),
                    isRecommended: false,
                    notes: [XcodeCleanupSource.permanentNote],
                    removal: .deleteBranch(repository: repository, name: branch.name)
                )
            }
            results.withLock { $0 += candidates }
        }
        return results.withLock { $0 }
    }

    /// Removing a worktree removes its folder, not its commits: those stay in the
    /// repository. What can be lost is what was never committed.
    private static func notes(for status: GitInspector.WorktreeStatus) -> [CleanupNote] {
        var notes: [CleanupNote] = []
        if status.uncommittedChangeCount > 0 {
            notes.append(.caution(
                String(localized: "\(status.uncommittedChangeCount) uncommitted"),
                String(localized: "Changed or new files that are not committed exist only in this folder.")
            ))
        } else {
            notes.append(.reassuring(
                String(localized: "Nothing uncommitted"),
                String(localized: "Every tracked change is committed, and commits stay in the repository. Files Git ignores, such as .env, are not checked.")
            ))
        }
        if status.strandedCommitCount > 0 {
            notes.append(.caution(
                String(localized: "\(status.strandedCommitCount) \(status.strandedCommitCount == 1 ? String(localized: "commit") : String(localized: "commits")) on no branch"),
                String(localized: "This worktree has no branch, and these commits are reachable only through it. Git discards them some time after it is removed.")
            ))
        }
        if let branch = status.containedInBranch {
            notes.append(.reassuring(
                String(localized: "Merged into \(branch)"),
                String(localized: "Every commit here is already part of \(branch).")
            ))
        } else if status.remoteBranchIsGone {
            notes.append(.neutral(
                String(localized: "Remote branch deleted"),
                String(localized: "The branch was pushed and later deleted on the remote, which usually means its pull request was merged.")
            ))
        } else if let unpushed = status.unpushedCommitCount, unpushed > 0 {
            notes.append(.neutral(
                String(localized: "\(unpushed) not pushed"),
                String(localized: "These commits are on no remote. They stay in the local repository if the worktree is removed.")
            ))
        }
        return notes
    }

    private func isRecent(_ lastModified: Int64) -> Bool {
        now.timeIntervalSince1970 - TimeInterval(lastModified) < Self.recentActivityInterval
    }

    private func abbreviated(_ path: String) -> String {
        if path == homePath { return "~" }
        return path.hasPrefix(homePath + "/") ? "~" + path.dropFirst(homePath.count) : path
    }
}

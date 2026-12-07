import Foundation

/// Read-only questions for Git. Every call disables optional locks, so asking never
/// rewrites a repository's index.
struct GitInspector: Sendable {
    /// A local branch that is checked out nowhere and adds nothing to the main branch.
    struct MergedBranch: Sendable, Equatable {
        let name: String
        let mainBranch: String
        let lastCommitDate: Date?
    }

    /// What Git knows about a worktree that bears on whether it is finished.
    struct WorktreeStatus: Sendable {
        let uncommittedChangeCount: Int
        /// Commits that exist on no remote, or `nil` when the repository has no remote.
        let unpushedCommitCount: Int?
        /// Commits of a worktree with no branch that nothing else refers to. Git would
        /// eventually discard them once the worktree is gone.
        let strandedCommitCount: Int
        /// The main branch, when every commit of the worktree is already part of it.
        let containedInBranch: String?
        /// The branch was pushed and its remote counterpart has since been deleted, as
        /// happens when a pull request is merged.
        let remoteBranchIsGone: Bool
        let lastCommitDate: Date?
        let lastCommitSubject: String?
    }

    struct LinkedWorktree: Sendable {
        let gitDirectory: String
        /// The repository the worktree belongs to.
        let repositoryPath: String
        let branch: String?
        let isLocked: Bool
        let isOrphaned: Bool
    }

    let executable: URL

    static func locate() -> GitInspector? {
        DeveloperTools.executable(named: "git").map(GitInspector.init(executable:))
    }

    /// Reads the `.git` file of a checkout. Returns `nil` unless it is a linked worktree;
    /// submodules use the same mechanism and are not candidates.
    static func linkedWorktree(at path: String) -> LinkedWorktree? {
        let gitFile = FileNode.joinedPath(path, ".git")
        guard let contents = try? String(contentsOfFile: gitFile, encoding: .utf8),
              let line = contents.split(whereSeparator: \.isNewline).first,
              line.hasPrefix("gitdir:")
        else { return nil }

        var gitDirectory = line.dropFirst("gitdir:".count).trimmingCharacters(in: .whitespaces)
        if !gitDirectory.hasPrefix("/") {
            gitDirectory = URL(filePath: path).appending(path: gitDirectory).standardizedFileURL.path
        }
        guard gitDirectory.contains("/worktrees/") else { return nil }

        let head = try? String(
            contentsOfFile: FileNode.joinedPath(gitDirectory, "HEAD"),
            encoding: .utf8
        ).trimmingCharacters(in: .whitespacesAndNewlines)
        let branch = head.flatMap { head -> String? in
            let prefix = "ref: refs/heads/"
            return head.hasPrefix(prefix) ? String(head.dropFirst(prefix.count)) : nil
        }

        return LinkedWorktree(
            gitDirectory: gitDirectory,
            repositoryPath: gitDirectory.components(separatedBy: "/.git/worktrees/").first
                ?? gitDirectory,
            branch: branch,
            isLocked: FileManager.default.fileExists(
                atPath: FileNode.joinedPath(gitDirectory, "locked")
            ),
            isOrphaned: !FileManager.default.fileExists(atPath: gitDirectory)
        )
    }

    /// The subset of `paths` that Git ignores in `repository`, or `nil` when Git could not
    /// answer. Tracked paths are never reported, even when a pattern matches them.
    func ignoredPaths(among paths: [String], inRepository repository: String) -> Set<String>? {
        // Ask with paths relative to the repository: Git rejects an absolute path that
        // reaches the checkout through a symbolic link, such as /tmp.
        let prefix = repository + "/"
        let relativePaths = paths.filter { $0.hasPrefix(prefix) }.map { $0.dropFirst(prefix.count) }

        var ignored: Set<String> = []
        for start in stride(from: 0, to: relativePaths.count, by: 100) {
            let batch = relativePaths[start..<min(start + 100, relativePaths.count)]
            guard let output = run(
                ["-C", repository, "check-ignore", "-z", "--stdin"],
                input: Data(batch.joined(separator: "\0").utf8)
            ), output.status == 0 || output.status == 1
            else { return nil }
            for path in output.standardOutput.split(separator: 0) {
                ignored.insert(prefix + String(decoding: path, as: UTF8.self))
            }
        }
        return ignored
    }

    /// Worktrees registered in `repository`, wherever they are on disk.
    static func registeredWorktreePaths(inRepository repository: String) -> [String] {
        let registry = FileNode.joinedPath(repository, ".git/worktrees")
        let names = (try? FileManager.default.contentsOfDirectory(atPath: registry)) ?? []
        return names.compactMap { name in
            // Each entry records where its worktree's `.git` file is.
            let record = FileNode.joinedPath(registry, "\(name)/gitdir")
            guard let gitFile = try? String(contentsOfFile: record, encoding: .utf8)
                .trimmingCharacters(in: .whitespacesAndNewlines),
                gitFile.hasSuffix("/.git")
            else { return nil }
            return String(gitFile.dropLast("/.git".count))
        }
    }

    func status(ofWorktreeAt path: String, branch: String?) -> WorktreeStatus? {
        guard let changes = run(["-C", path, "status", "--porcelain"]), changes.status == 0
        else { return nil }
        let changeCount = changes.standardOutput.split(separator: UInt8(ascii: "\n")).count

        var unpushedCount: Int?
        if let remotes = text(["-C", path, "remote"]), !remotes.isEmpty,
           let unpushed = text(["-C", path, "rev-list", "--count", "HEAD", "--not", "--remotes"]) {
            unpushedCount = Int(unpushed)
        }

        var containedInBranch: String?
        if let main = mainBranch(at: path), main.name != branch,
           let ancestry = run(["-C", path, "merge-base", "--is-ancestor", "HEAD", main.ref]),
           ancestry.status == 0 {
            containedInBranch = main.name
        }

        // Commits stay in the repository when a worktree goes, as long as a branch or
        // tag still leads to them. Without a branch, they may have no other home.
        var strandedCommitCount = 0
        if branch == nil,
           let stranded = text([
               "-C", path, "rev-list", "--count", "HEAD", "--not", "--branches", "--remotes", "--tags"
           ]) {
            strandedCommitCount = Int(stranded) ?? 0
        }

        var remoteBranchIsGone = false
        if let branch,
           let tracking = text([
               "-C", path, "for-each-ref", "--format=%(upstream:track)", "refs/heads/\(branch)"
           ]) {
            remoteBranchIsGone = tracking.contains("gone")
        }

        var lastCommitDate: Date?
        var lastCommitSubject: String?
        if let commit = text(["-C", path, "log", "-1", "--format=%ct%x09%s"]) {
            let parts = commit.split(separator: "\t", maxSplits: 1)
            lastCommitDate = parts.first.flatMap { TimeInterval($0) }.map(Date.init(timeIntervalSince1970:))
            lastCommitSubject = parts.count > 1 ? String(parts[1]) : nil
        }

        return WorktreeStatus(
            uncommittedChangeCount: changeCount,
            unpushedCommitCount: unpushedCount,
            strandedCommitCount: strandedCommitCount,
            containedInBranch: containedInBranch,
            remoteBranchIsGone: remoteBranchIsGone,
            lastCommitDate: lastCommitDate,
            lastCommitSubject: lastCommitSubject
        )
    }

    /// Local branches that could be deleted without losing a commit: every one of
    /// their commits is in the main branch, and no worktree has them checked out.
    func mergedBranches(inRepository repository: String) -> [MergedBranch] {
        guard let main = mainBranch(at: repository),
              let listing = text([
                  "-C", repository, "for-each-ref", "--merged", main.ref,
                  "--format=%(refname:short)%09%(worktreepath)%09%(committerdate:unix)",
                  "refs/heads"
              ])
        else { return [] }

        return listing.split(whereSeparator: \.isNewline).compactMap { line in
            let fields = line.split(separator: "\t", omittingEmptySubsequences: false)
            guard fields.count == 3, fields[1].isEmpty else { return nil }
            let name = String(fields[0])
            guard name != main.name else { return nil }
            return MergedBranch(
                name: name,
                mainBranch: main.name,
                lastCommitDate: TimeInterval(fields[2]).map(Date.init(timeIntervalSince1970:))
            )
        }
    }

    /// The branch work is merged into: what the remote calls its default, or failing
    /// that a local `main` or `master`.
    private func mainBranch(at path: String) -> (name: String, ref: String)? {
        if let remoteHead = text([
            "-C", path, "symbolic-ref", "--quiet", "--short", "refs/remotes/origin/HEAD"
        ]), !remoteHead.isEmpty {
            let name = remoteHead.split(separator: "/", maxSplits: 1).last.map(String.init)
            return (name ?? remoteHead, remoteHead)
        }
        for name in ["main", "master"] {
            let ref = "refs/heads/\(name)"
            if run(["-C", path, "rev-parse", "--verify", "--quiet", ref])?.status == 0 {
                return (name, ref)
            }
        }
        return nil
    }

    /// The trimmed output of a Git command, or `nil` when it failed.
    private func text(_ arguments: [String]) -> String? {
        guard let output = run(arguments), output.status == 0 else { return nil }
        return String(decoding: output.standardOutput, as: UTF8.self)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func run(_ arguments: [String], input: Data? = nil) -> ProcessRunner.Output? {
        ProcessRunner.run(
            executable,
            arguments: arguments,
            environment: [
                "GIT_OPTIONAL_LOCKS": "0",
                "GIT_TERMINAL_PROMPT": "0",
                "LC_ALL": "C"
            ],
            input: input
        )
    }
}

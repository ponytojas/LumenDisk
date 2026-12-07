import Foundation
import Testing
@testable import LumenDisk

struct GitInspectorTests {
    @Test
    func recognisesALinkedWorktreeAndReadsItsBranch() throws {
        let rootURL = FileManager.default.temporaryDirectory
            .appending(path: UUID().uuidString, directoryHint: .isDirectory)
        let gitDirectory = rootURL.appending(path: "repo/.git/worktrees/feature")
        let worktreeURL = rootURL.appending(path: "feature", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: gitDirectory, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: worktreeURL, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: rootURL) }

        try Data("ref: refs/heads/feature/login\n".utf8)
            .write(to: gitDirectory.appending(path: "HEAD"))
        try Data("gitdir: \(gitDirectory.path)\n".utf8)
            .write(to: worktreeURL.appending(path: ".git"))

        let worktree = try #require(GitInspector.linkedWorktree(at: worktreeURL.path))
        #expect(worktree.branch == "feature/login")
        #expect(!worktree.isLocked)
        #expect(!worktree.isOrphaned)

        try Data().write(to: gitDirectory.appending(path: "locked"))
        #expect(GitInspector.linkedWorktree(at: worktreeURL.path)?.isLocked == true)

        try FileManager.default.removeItem(at: rootURL.appending(path: "repo"))
        #expect(GitInspector.linkedWorktree(at: worktreeURL.path)?.isOrphaned == true)
    }

    @Test
    func doesNotMistakeASubmoduleForAWorktree() throws {
        let checkoutURL = FileManager.default.temporaryDirectory
            .appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: checkoutURL, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: checkoutURL) }

        try Data("gitdir: ../.git/modules/library\n".utf8)
            .write(to: checkoutURL.appending(path: ".git"))

        #expect(GitInspector.linkedWorktree(at: checkoutURL.path) == nil)
    }

    @Test
    func reportsIgnoredFoldersAndUnsavedWorkInARealRepository() throws {
        let git = try #require(GitInspector.locate(), "Git is not installed")
        let repositoryURL = FileManager.default.temporaryDirectory
            .appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(
            at: repositoryURL.appending(path: "node_modules"),
            withIntermediateDirectories: true
        )
        try FileManager.default.createDirectory(
            at: repositoryURL.appending(path: "dist"),
            withIntermediateDirectories: true
        )
        defer { try? FileManager.default.removeItem(at: repositoryURL) }
        // The temporary folder is reached through a symbolic link, as /tmp would be.
        let repository = repositoryURL.path

        func run(_ arguments: String...) throws {
            let output = ProcessRunner.run(git.executable, arguments: ["-C", repository] + arguments)
            try #require(output?.status == 0)
        }
        try Data("node_modules/\n".utf8).write(to: repositoryURL.appending(path: ".gitignore"))
        try Data("x".utf8).write(to: repositoryURL.appending(path: "node_modules/a.js"))
        try Data("x".utf8).write(to: repositoryURL.appending(path: "dist/bundle.js"))
        try run("init", "--quiet")
        try run("add", ".")
        try run(
            "-c", "user.name=Test", "-c", "user.email=test@example.com",
            "commit", "--quiet", "--message", "Initial"
        )

        let ignored = try #require(
            git.ignoredPaths(
                among: ["\(repository)/node_modules", "\(repository)/dist"],
                inRepository: repository
            )
        )
        #expect(ignored == ["\(repository)/node_modules"])

        #expect(git.status(ofWorktreeAt: repository, branch: nil)?.uncommittedChangeCount == 0)
        try Data("y".utf8).write(to: repositoryURL.appending(path: "new.txt"))
        let status = try #require(git.status(ofWorktreeAt: repository, branch: nil))
        #expect(status.uncommittedChangeCount == 1)
        #expect(status.unpushedCommitCount == nil)
    }

    @Test
    func tellsWhatRemovingAWorktreeWouldLose() throws {
        let git = try #require(GitInspector.locate(), "Git is not installed")
        let fixture = try WorktreeFixture(git: git)
        defer { fixture.remove() }

        // A worktree on a branch that has nothing main lacks.
        let merged = try fixture.addWorktree(named: "merged", arguments: ["-b", "feature/merged"])
        let linked = try #require(GitInspector.linkedWorktree(at: merged))
        #expect(linked.branch == "feature/merged")
        #expect(linked.repositoryPath == fixture.repository)
        #expect(GitInspector.registeredWorktreePaths(inRepository: fixture.repository) == [merged])

        var status = try #require(git.status(ofWorktreeAt: merged, branch: linked.branch))
        #expect(status.uncommittedChangeCount == 0)
        #expect(status.containedInBranch == "main")
        #expect(status.strandedCommitCount == 0)
        #expect(status.unpushedCommitCount == nil)
        #expect(status.lastCommitSubject == "Initial")
        #expect(status.lastCommitDate != nil)

        // A commit of its own: no longer contained in main, but safe on its branch.
        try fixture.commitFile(named: "feature.txt", in: merged, message: "Add feature")
        status = try #require(git.status(ofWorktreeAt: merged, branch: linked.branch))
        #expect(status.containedInBranch == nil)
        #expect(status.strandedCommitCount == 0)
        #expect(status.lastCommitSubject == "Add feature")

        // A commit made with no branch exists nowhere else.
        let detached = try fixture.addWorktree(named: "detached", arguments: ["--detach"])
        try fixture.commitFile(named: "experiment.txt", in: detached, message: "Experiment")
        let detachedWorktree = try #require(GitInspector.linkedWorktree(at: detached))
        #expect(detachedWorktree.branch == nil)
        status = try #require(git.status(ofWorktreeAt: detached, branch: nil))
        #expect(status.strandedCommitCount == 1)
        #expect(status.containedInBranch == nil)

        try Data("draft".utf8).write(to: URL(filePath: detached).appending(path: "notes.txt"))
        #expect(git.status(ofWorktreeAt: detached, branch: nil)?.uncommittedChangeCount == 1)
    }

    @Test
    func listsBranchesThatAddNothingToMainAndDeletesOnlyThose() throws {
        let git = try #require(GitInspector.locate(), "Git is not installed")
        let fixture = try WorktreeFixture(git: git)
        defer { fixture.remove() }
        let repository = fixture.repository

        // Merged and checked out nowhere: the only one that can go.
        try fixture.run(in: repository, "branch", "merged")
        // Ahead of main.
        try fixture.run(in: repository, "switch", "--quiet", "--create", "unmerged")
        try fixture.commitFile(named: "work.txt", in: repository, message: "Work")
        try fixture.run(in: repository, "switch", "--quiet", "main")
        // Merged, but a worktree has it checked out.
        _ = try fixture.addWorktree(named: "busy", arguments: ["-b", "in-use"])

        let branches = git.mergedBranches(inRepository: repository)
        #expect(branches.map(\.name) == ["merged"])
        #expect(branches.first?.mainBranch == "main")
        #expect(branches.first?.lastCommitDate != nil)

        let maintenance = GitMaintenance(inspector: git)
        #expect(!maintenance.deleteMergedBranch(named: "unmerged", inRepository: repository))
        #expect(!maintenance.deleteMergedBranch(named: "in-use", inRepository: repository))
        #expect(!maintenance.deleteMergedBranch(named: "main", inRepository: repository))
        #expect(maintenance.deleteMergedBranch(named: "merged", inRepository: repository))
        #expect(git.mergedBranches(inRepository: repository).isEmpty)
        // The branch with work of its own is untouched.
        try fixture.run(in: repository, "rev-parse", "--verify", "--quiet", "refs/heads/unmerged")
    }
}

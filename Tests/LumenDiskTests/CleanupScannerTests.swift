import Foundation
import Testing
@testable import LumenDisk

struct CleanupScannerTests {
    @Test
    func describesWorktreesIncludingThoseOutsideTheScannedFolder() async throws {
        let git = try #require(GitInspector.locate(), "Git is not installed")
        let fixture = try WorktreeFixture(git: git)
        defer { fixture.remove() }

        let merged = try fixture.addWorktree(named: "merged", arguments: ["-b", "feature/merged"])
        let detached = try fixture.addWorktree(named: "detached", arguments: ["--detach"])
        try fixture.commitFile(named: "experiment.txt", in: detached, message: "Experiment")
        try Data("draft".utf8).write(to: URL(filePath: detached).appending(path: "notes.txt"))

        // Only the repository is scanned; its worktrees are siblings of it.
        let root = try await DiskScanner().scan(
            url: URL(filePath: fixture.repository, directoryHint: .isDirectory)
        ) { _ in }
        let scanner = CleanupScanner(homePath: fixture.folder, runningBundleIdentifiers: [])
        let candidates = await scanner.candidates(in: root)
        let worktrees = Dictionary(
            uniqueKeysWithValues: candidates.filter { $0.category == .worktrees }.map { ($0.path, $0) }
        )

        #expect(Set(worktrees.keys) == [merged, detached])
        #expect(worktrees.values.allSatisfy { !$0.isRecommended })
        #expect(worktrees.values.allSatisfy { $0.group == "~/repo" })
        #expect(worktrees.values.allSatisfy { $0.byteCount > 0 })

        let mergedCandidate = try #require(worktrees[merged])
        #expect(mergedCandidate.title == "merged")
        #expect(mergedCandidate.detail == "feature/merged · ~/merged")
        #expect(mergedCandidate.secondaryDetail?.hasSuffix(": Initial") == true)
        #expect(mergedCandidate.notes.map(\.text) == ["Nothing uncommitted", "Merged into main"])
        #expect(mergedCandidate.notes.allSatisfy { $0.tone == .reassuring })

        // The repository's record of the worktree goes to the Bin with it.
        #expect(mergedCandidate.companionPaths == ["\(fixture.repository)/.git/worktrees/merged"])

        // A branch that is checked out in a worktree is not offered for deletion.
        try fixture.run(in: fixture.repository, "branch", "stale")
        let branches = await scanner.candidates(in: root).filter { $0.category == .branches }
        #expect(branches.map(\.title) == ["stale"])
        #expect(branches.first?.removal == .deleteBranch(repository: fixture.repository, name: "stale"))
        #expect(branches.first?.group == "~/repo")
        #expect(branches.first?.isRecommended == false)

        let detachedCandidate = try #require(worktrees[detached])
        #expect(detachedCandidate.detail == "No branch · ~/detached")
        #expect(detachedCandidate.notes.map(\.text) == ["1 uncommitted", "1 commit on no branch"])
        #expect(detachedCandidate.notes.allSatisfy { $0.tone == .caution })
    }
}

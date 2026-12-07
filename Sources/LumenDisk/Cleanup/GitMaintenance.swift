import Foundation

/// The one change Lumen makes inside a repository, and only when asked: deleting a
/// local branch whose commits are already in the main branch.
struct GitMaintenance: Sendable {
    let inspector: GitInspector

    /// Deletes `branch` after checking again that the main branch contains it, so
    /// nothing can be lost even if the repository changed since it was listed.
    func deleteMergedBranch(named branch: String, inRepository repository: String) -> Bool {
        guard inspector.mergedBranches(inRepository: repository).contains(where: { $0.name == branch })
        else { return false }
        return ProcessRunner.run(
            inspector.executable,
            arguments: ["-C", repository, "branch", "--delete", "--force", branch],
            environment: ["GIT_TERMINAL_PROMPT": "0", "LC_ALL": "C"]
        )?.status == 0
    }
}

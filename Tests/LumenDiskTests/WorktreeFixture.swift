import Darwin
import Foundation
import Testing
@testable import LumenDisk

/// A real repository with one commit on `main`, in a temporary folder, to which linked
/// worktrees can be added as siblings.
struct WorktreeFixture {
    let git: GitInspector
    /// The folder holding the repository and its worktrees, with symbolic links
    /// resolved the way Git records paths.
    let folder: String
    let repository: String

    init(git: GitInspector) throws {
        self.git = git
        let temporaryURL = FileManager.default.temporaryDirectory
            .appending(path: "worktrees-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: temporaryURL, withIntermediateDirectories: true)

        let resolved = try #require(realpath(temporaryURL.path, nil))
        defer { free(resolved) }
        folder = String(cString: resolved)
        repository = FileNode.joinedPath(folder, "repo")

        try FileManager.default.createDirectory(atPath: repository, withIntermediateDirectories: true)
        try run(in: repository, "init", "--quiet", "--initial-branch=main")
        try commitFile(named: "README.md", in: repository, message: "Initial")
    }

    func remove() {
        try? FileManager.default.removeItem(atPath: folder)
    }

    /// Adds a worktree beside the repository and returns its path.
    func addWorktree(named name: String, arguments: [String]) throws -> String {
        let path = FileNode.joinedPath(folder, name)
        try run(in: repository, ["worktree", "add", "--quiet"] + arguments + [path])
        return path
    }

    func commitFile(named name: String, in checkout: String, message: String) throws {
        try Data(name.utf8).write(to: URL(filePath: checkout).appending(path: name))
        try run(in: checkout, "add", name)
        try run(
            in: checkout,
            "-c", "user.name=Test", "-c", "user.email=test@example.com",
            "-c", "commit.gpgsign=false",
            "commit", "--quiet", "--message", message
        )
    }

    func run(in checkout: String, _ arguments: String...) throws {
        try run(in: checkout, arguments)
    }

    func run(in checkout: String, _ arguments: [String]) throws {
        let output = ProcessRunner.run(git.executable, arguments: ["-C", checkout] + arguments)
        try #require(output?.status == 0, "git \(arguments.joined(separator: " ")) failed")
    }
}

import Foundation

/// Finds cleanup suggestions in an existing scan without touching the disk again.
struct CleanupTreeAnalyzer {
    struct Artifact: Sendable {
        let path: String
        let name: String
        let byteCount: Int64
        let rule: ProjectArtifactRule
        let projectPath: String
        /// Newest modification anywhere in the project, including the artifact itself.
        let projectLastModified: Int64
        /// The enclosing Git checkout, when there is one.
        let repositoryPath: String?
    }

    /// A folder whose `.git` is a file rather than a directory: a linked worktree or a
    /// submodule. Telling them apart means reading that file, which the caller does.
    struct LinkedCheckout: Sendable {
        let path: String
        let name: String
        let byteCount: Int64
        let lastModified: Int64
    }

    struct Findings: Sendable {
        var artifacts: [Artifact] = []
        var linkedCheckouts: [LinkedCheckout] = []
        /// Every checkout with a `.git` folder of its own.
        var repositories: [String] = []
        /// Repositories that have registered worktrees, which may live outside the scan.
        var repositoriesWithWorktrees: [String] = []
    }

    /// Folders smaller than this are not worth a row.
    static let minimumArtifactByteCount: Int64 = 1_048_576

    let homePath: String

    func findings(in root: FileNode) -> Findings {
        var findings = Findings()
        visit(root, repositoryPath: nil, findings: &findings)
        return findings
    }

    private func visit(_ node: FileNode, repositoryPath: String?, findings: inout Findings) {
        var gitEntry: FileNode?
        var hasArtifactName = false
        for child in node.children {
            if child.name == ".git" {
                gitEntry = child
            } else if child.isDirectory,
                      ProjectArtifactRule.rule(forDirectoryNamed: child.name) != nil {
                hasArtifactName = true
            }
        }

        let nodePath = gitEntry != nil || hasArtifactName ? node.path : ""
        var repositoryPath = repositoryPath
        if let gitEntry {
            repositoryPath = nodePath
            if gitEntry.isDirectory {
                findings.repositories.append(nodePath)
                if gitEntry.child(named: "worktrees")?.children.isEmpty == false {
                    findings.repositoriesWithWorktrees.append(nodePath)
                }
            } else {
                findings.linkedCheckouts.append(
                    LinkedCheckout(
                        path: nodePath,
                        name: node.name,
                        byteCount: node.byteCount,
                        lastModified: node.lastModified
                    )
                )
            }
        }

        for child in node.children where child.isDirectory {
            if hasArtifactName,
               let rule = ProjectArtifactRule.rule(forDirectoryNamed: child.name),
               isArtifact(child, rule: rule, in: node) {
                if child.byteCount >= Self.minimumArtifactByteCount {
                    findings.artifacts.append(
                        Artifact(
                            path: child.path,
                            name: child.name,
                            byteCount: child.byteCount,
                            rule: rule,
                            projectPath: nodePath,
                            projectLastModified: node.lastModified,
                            repositoryPath: repositoryPath
                        )
                    )
                }
                continue
            }

            guard child.canNavigate else { continue }
            if child.name.hasPrefix(".") {
                visitHiddenDirectory(child, repositoryPath: repositoryPath, findings: &findings)
            } else if UserContentPolicy.shouldDescend(into: child, parent: node, homePath: homePath) {
                visit(child, repositoryPath: repositoryPath, findings: &findings)
            }
        }
    }

    /// Hidden folders hold tool state, where a `node_modules` is part of an installed
    /// tool rather than a project. The only ones entered are the places coding agents
    /// and Git conventions keep worktrees.
    private func visitHiddenDirectory(
        _ node: FileNode,
        repositoryPath: String?,
        findings: inout Findings
    ) {
        if node.name == ".worktrees" {
            visit(node, repositoryPath: nil, findings: &findings)
        } else if Self.agentDirectoryNames.contains(node.name),
                  let worktrees = node.child(named: "worktrees"),
                  worktrees.canNavigate {
            visit(worktrees, repositoryPath: nil, findings: &findings)
        }
    }

    private func isArtifact(
        _ candidate: FileNode,
        rule: ProjectArtifactRule,
        in project: FileNode
    ) -> Bool {
        if let markerInside = rule.markerInside {
            // Collapsed folders have no indexed children, so this one check reads the disk.
            return candidate.child(named: markerInside) != nil
                || FileManager.default.fileExists(
                    atPath: FileNode.joinedPath(candidate.path, markerInside)
                )
        }
        return project.children.contains { rule.matches(siblingNamed: $0.name) }
    }

    private static let agentDirectoryNames: Set<String> = [".claude", ".codex", ".cursor", ".t3"]
}

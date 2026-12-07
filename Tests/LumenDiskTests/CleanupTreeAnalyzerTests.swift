import Testing
@testable import LumenDisk

struct CleanupTreeAnalyzerTests {
    private let megabyte: Int64 = 1_048_576
    private let analyzer = CleanupTreeAnalyzer(homePath: "/Users/me")

    @Test
    func findsDependenciesNextToTheFileThatIdentifiesTheProject() throws {
        let root = FileNode.testDirectory(
            path: "/Users/me",
            children: [
                .testDirectory(
                    path: "/Users/me/dev/app",
                    modified: 1_000,
                    children: [
                        .testFile(path: "/Users/me/dev/app/package.json", bytes: 1, modified: 2_000),
                        .testDirectory(path: "/Users/me/dev/app/.git"),
                        .testDirectory(
                            path: "/Users/me/dev/app/node_modules",
                            dependencyKind: .javaScript,
                            ownBytes: 300 * megabyte
                        )
                    ]
                )
            ].wrapped(in: "/Users/me/dev")
        )

        let artifact = try #require(analyzer.findings(in: root).artifacts.first)

        #expect(artifact.path == "/Users/me/dev/app/node_modules")
        #expect(artifact.projectPath == "/Users/me/dev/app")
        #expect(artifact.repositoryPath == "/Users/me/dev/app")
        #expect(artifact.projectLastModified == 2_000)
        #expect(artifact.byteCount == 300 * megabyte)
    }

    @Test
    func ignoresAFolderThatOnlySharesTheName() {
        let root = FileNode.testDirectory(
            path: "/Users/me",
            children: [
                // No package.json beside it: a stray folder, or a tool's own install.
                .testDirectory(
                    path: "/Users/me/node_modules",
                    dependencyKind: .javaScript,
                    ownBytes: 300 * megabyte
                ),
                .testDirectory(
                    path: "/Users/me/Podcasts",
                    children: [
                        .testDirectory(
                            path: "/Users/me/Podcasts/Pods",
                            dependencyKind: .cocoaPods,
                            ownBytes: 300 * megabyte
                        ),
                        .testDirectory(
                            path: "/Users/me/Podcasts/build",
                            children: [.testFile(path: "/Users/me/Podcasts/build/a", bytes: 300 * megabyte)]
                        )
                    ]
                )
            ]
        )

        #expect(analyzer.findings(in: root).artifacts.isEmpty)
    }

    @Test
    func staysOutOfToolStateAndApplications() {
        let project: (String) -> FileNode = { path in
            .testDirectory(
                path: path,
                children: [
                    .testFile(path: "\(path)/package.json", bytes: 1),
                    .testDirectory(
                        path: "\(path)/node_modules",
                        dependencyKind: .javaScript,
                        ownBytes: 300 * self.megabyte
                    )
                ]
            )
        }
        let root = FileNode.testDirectory(
            path: "/Users/me",
            children: [
                .testDirectory(
                    path: "/Users/me/.vscode",
                    children: [project("/Users/me/.vscode/extension")]
                ),
                .testDirectory(
                    path: "/Users/me/Library",
                    children: [project("/Users/me/Library/tool")]
                ),
                .testDirectory(
                    path: "/Users/me/Tools/Editor.app",
                    children: [project("/Users/me/Tools/Editor.app/Contents")]
                )
            ]
        )

        #expect(analyzer.findings(in: root).artifacts.isEmpty)
    }

    @Test
    func skipsArtifactsTooSmallToMatter() {
        let root = FileNode.testDirectory(
            path: "/Users/me/app",
            children: [
                .testFile(path: "/Users/me/app/Cargo.toml", bytes: 1),
                .testDirectory(
                    path: "/Users/me/app/target",
                    children: [.testFile(path: "/Users/me/app/target/a", bytes: 1_000)]
                )
            ]
        )

        #expect(analyzer.findings(in: root).artifacts.isEmpty)
    }

    @Test
    func reportsCheckoutsWhoseGitEntryIsAFileIncludingAgentWorktrees() {
        let worktree: (String) -> FileNode = { path in
            .testDirectory(
                path: path,
                modified: 5_000,
                children: [
                    .testFile(path: "\(path)/.git", bytes: 1),
                    .testFile(path: "\(path)/package.json", bytes: 1),
                    .testDirectory(
                        path: "\(path)/node_modules",
                        dependencyKind: .javaScript,
                        ownBytes: 300 * self.megabyte
                    )
                ]
            )
        }
        let root = FileNode.testDirectory(
            path: "/Users/me/dev/app",
            children: [
                .testDirectory(path: "/Users/me/dev/app/.git"),
                .testDirectory(
                    path: "/Users/me/dev/app/.claude",
                    children: [
                        .testDirectory(
                            path: "/Users/me/dev/app/.claude/worktrees",
                            children: [worktree("/Users/me/dev/app/.claude/worktrees/feature")]
                        ),
                        // Other agent state is not a place to look for projects.
                        .testDirectory(
                            path: "/Users/me/dev/app/.claude/plugins",
                            children: [worktree("/Users/me/dev/app/.claude/plugins/tool")]
                        )
                    ]
                ),
                worktree("/Users/me/dev/app/sibling-worktree")
            ]
        )

        let findings = analyzer.findings(in: root)

        #expect(
            Set(findings.linkedCheckouts.map(\.path)) == [
                "/Users/me/dev/app/.claude/worktrees/feature",
                "/Users/me/dev/app/sibling-worktree"
            ]
        )
        // The dependencies inside each worktree are offered separately from the worktree.
        #expect(findings.artifacts.count == 2)
        #expect(
            findings.artifacts.allSatisfy { $0.repositoryPath == $0.projectPath }
        )
    }

    @Test
    func reportsRepositoriesThatHaveWorktreesRegistered() {
        let repository: (String, [FileNode]) -> FileNode = { path, registry in
            .testDirectory(
                path: path,
                children: [
                    .testDirectory(
                        path: "\(path)/.git",
                        children: [.testDirectory(path: "\(path)/.git/worktrees", children: registry)]
                    )
                ]
            )
        }
        let root = FileNode.testDirectory(
            path: "/Users/me/dev",
            children: [
                repository(
                    "/Users/me/dev/with",
                    [.testDirectory(path: "/Users/me/dev/with/.git/worktrees/feature")]
                ),
                repository("/Users/me/dev/without", [])
            ]
        )

        #expect(analyzer.findings(in: root).repositoriesWithWorktrees == ["/Users/me/dev/with"])
    }

    @Test(arguments: [
        ("node_modules", "package.json", true),
        ("target", "Cargo.toml", true),
        ("target", "package.json", false),
        ("DerivedData", "App.xcodeproj", true),
        ("dist", "package.json", true),
        ("vendor", "composer.json", false)
    ])
    func rulesNeedTheirOwnProjectMarker(directory: String, sibling: String, expected: Bool) {
        let rule = ProjectArtifactRule.rule(forDirectoryNamed: directory)
        #expect((rule?.matches(siblingNamed: sibling) ?? false) == expected)
    }
}

private extension [FileNode] {
    /// Nests the nodes in the folder at `path`, for trees that need an in-between level.
    func wrapped(in path: String) -> [FileNode] {
        [.testDirectory(path: path, children: self)]
    }
}

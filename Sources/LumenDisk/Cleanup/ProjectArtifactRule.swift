import Foundation

/// A folder name that tools recreate, valid only next to one of the files that identify
/// the kind of project it belongs to. Requiring that neighbour is what keeps a stray
/// folder that merely shares the name out of the suggestions.
struct ProjectArtifactRule: Sendable {
    enum Kind: Sendable {
        case dependencies
        case buildOutput
        case toolCache
    }

    let kind: Kind
    /// File names found beside the folder. A leading `*` matches by suffix.
    let markers: [String]
    /// Names such as `dist` are sometimes committed, so they are only suggested by
    /// default when Git confirms it ignores them.
    var needsGitConfirmation = false
    /// Python environments are recognised by a file inside them rather than beside them.
    var markerInside: String?

    var title: String {
        switch kind {
        case .dependencies:
            String(localized: "Dependencies")
        case .buildOutput:
            String(localized: "Build output")
        case .toolCache:
            String(localized: "Tool cache")
        }
    }

    func matches(siblingNamed name: String) -> Bool {
        markers.contains { marker in
            marker.hasPrefix("*") ? name.hasSuffix(marker.dropFirst()) : name == marker
        }
    }

    static func rule(forDirectoryNamed name: String) -> ProjectArtifactRule? {
        rules[name]
    }

    private static let nodeMarkers = ["package.json"]
    private static let gradleMarkers = [
        "build.gradle", "build.gradle.kts", "settings.gradle", "settings.gradle.kts"
    ]
    private static let pythonMarkers = [
        "pyproject.toml", "setup.py", "setup.cfg", "requirements.txt", "tox.ini", "pytest.ini"
    ]

    private static let rules: [String: ProjectArtifactRule] = {
        var rules: [String: ProjectArtifactRule] = [
            "node_modules": ProjectArtifactRule(kind: .dependencies, markers: nodeMarkers),
            "Pods": ProjectArtifactRule(kind: .dependencies, markers: ["Podfile"]),
            "Carthage": ProjectArtifactRule(kind: .dependencies, markers: ["Cartfile"]),
            ".build": ProjectArtifactRule(kind: .buildOutput, markers: ["Package.swift"]),
            "DerivedData": ProjectArtifactRule(
                kind: .buildOutput,
                markers: ["Package.swift", "*.xcodeproj", "*.xcworkspace"]
            ),
            ".venv": ProjectArtifactRule(
                kind: .dependencies,
                markers: [],
                markerInside: "pyvenv.cfg"
            ),
            "venv": ProjectArtifactRule(
                kind: .dependencies,
                markers: [],
                markerInside: "pyvenv.cfg"
            ),
            "target": ProjectArtifactRule(kind: .buildOutput, markers: ["Cargo.toml", "pom.xml"]),
            "build": ProjectArtifactRule(
                kind: .buildOutput,
                markers: gradleMarkers + ["pubspec.yaml", "CMakeLists.txt", "package.json"],
                needsGitConfirmation: true
            ),
            "dist": ProjectArtifactRule(
                kind: .buildOutput,
                markers: nodeMarkers + ["pyproject.toml", "setup.py"],
                needsGitConfirmation: true
            ),
            "coverage": ProjectArtifactRule(
                kind: .buildOutput,
                markers: nodeMarkers,
                needsGitConfirmation: true
            ),
            ".gradle": ProjectArtifactRule(kind: .toolCache, markers: gradleMarkers),
            ".cxx": ProjectArtifactRule(
                kind: .buildOutput,
                markers: gradleMarkers + ["CMakeLists.txt"]
            ),
            ".dart_tool": ProjectArtifactRule(kind: .toolCache, markers: ["pubspec.yaml"]),
            ".zig-cache": ProjectArtifactRule(kind: .toolCache, markers: ["build.zig"]),
            "zig-out": ProjectArtifactRule(kind: .buildOutput, markers: ["build.zig"]),
            ".terragrunt-cache": ProjectArtifactRule(
                kind: .toolCache,
                markers: ["terragrunt.hcl"]
            )
        ]
        for name in [".next", ".nuxt", ".output", ".svelte-kit", ".angular", ".astro", ".expo"] {
            rules[name] = ProjectArtifactRule(kind: .buildOutput, markers: nodeMarkers)
        }
        for name in [".turbo", ".parcel-cache"] {
            rules[name] = ProjectArtifactRule(kind: .toolCache, markers: nodeMarkers)
        }
        for name in [".tox", ".nox", ".pytest_cache", ".mypy_cache", ".ruff_cache"] {
            rules[name] = ProjectArtifactRule(kind: .toolCache, markers: pythonMarkers)
        }
        return rules
    }()
}

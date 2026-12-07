import Foundation

enum CleanupCategory: String, CaseIterable, Identifiable, Sendable {
    case developerCaches
    case xcode
    case projectArtifacts
    case worktrees
    case branches
    case docker
    case appCaches
    case logs
    case snapshots
    case bin

    var id: String {
        rawValue
    }

    var title: String {
        switch self {
        case .developerCaches:
            String(localized: "Developer caches")
        case .xcode:
            "Xcode"
        case .projectArtifacts:
            String(localized: "Project build artifacts")
        case .worktrees:
            String(localized: "Git worktrees")
        case .branches:
            String(localized: "Merged branches")
        case .docker:
            "Docker"
        case .appCaches:
            String(localized: "App caches")
        case .logs:
            String(localized: "Logs")
        case .snapshots:
            String(localized: "Local snapshots")
        case .bin:
            String(localized: "Bin")
        }
    }

    var summary: String {
        switch self {
        case .developerCaches:
            String(localized: "Downloads and build products that your tools recreate on demand.")
        case .xcode:
            String(localized: "Device support files, simulators without a runtime, and archives of past builds.")
        case .projectArtifacts:
            String(localized: "Dependencies and build output inside projects. Reinstall or rebuild to get them back.")
        case .worktrees:
            String(localized: "Extra checkouts of a repository. Review each one: only you know whether it is finished.")
        case .branches:
            String(localized: "Local branches whose commits are already in the main branch. They take no space worth counting.")
        case .docker:
            String(localized: "Images, containers, volumes, and build cache that nothing is using.")
        case .appCaches:
            String(localized: "Temporary data apps keep to start faster. Apps rebuild it, sometimes by downloading again.")
        case .logs:
            String(localized: "Diagnostic history written by apps. Nothing depends on it.")
        case .snapshots:
            String(localized: "Time Machine keeps these to restore recent versions. macOS removes them itself when space runs low.")
        case .bin:
            String(localized: "What you already moved to the Bin still takes space until it is emptied.")
        }
    }

    var systemImage: String {
        switch self {
        case .developerCaches:
            "hammer.fill"
        case .xcode:
            "wrench.and.screwdriver.fill"
        case .projectArtifacts:
            "shippingbox.fill"
        case .worktrees:
            "arrow.triangle.branch"
        case .branches:
            "arrow.triangle.merge"
        case .docker:
            "cube.box.fill"
        case .appCaches:
            "square.stack.3d.up.fill"
        case .logs:
            "doc.text.fill"
        case .snapshots:
            "clock.arrow.circlepath"
        case .bin:
            "trash.fill"
        }
    }

    /// Whether the category depends on the folder index produced by a scan.
    var requiresScan: Bool {
        self == .projectArtifacts || self == .worktrees || self == .branches
    }

    /// Whether everything in it is recreated on demand, so deleting it outright instead
    /// of moving it to the Bin loses nothing.
    var isRegenerable: Bool {
        self == .developerCaches || self == .appCaches || self == .logs
    }
}

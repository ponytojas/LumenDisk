import Foundation

/// The kinds of data Docker reports as reclaimable.
enum DockerResource: String, CaseIterable, Hashable, Sendable {
    case images
    case containers
    case volumes
    case buildCache

    /// The name `docker system df` gives the row.
    var reportedType: String {
        switch self {
        case .images:
            "Images"
        case .containers:
            "Containers"
        case .volumes:
            "Local Volumes"
        case .buildCache:
            "Build Cache"
        }
    }

    var title: String {
        switch self {
        case .images:
            String(localized: "Unused images")
        case .containers:
            String(localized: "Stopped containers")
        case .volumes:
            String(localized: "Unused volumes")
        case .buildCache:
            String(localized: "Build cache")
        }
    }

    var detail: String {
        switch self {
        case .images:
            String(localized: "Images no container uses. Docker pulls or builds them again when needed.")
        case .containers:
            String(localized: "Containers that are not running, with anything written inside them.")
        case .volumes:
            String(localized: "Volumes no container uses.")
        case .buildCache:
            String(localized: "Layers kept to make the next build faster.")
        }
    }

    /// The command that reclaims what `docker system df` counts as reclaimable.
    var pruneArguments: [String] {
        switch self {
        case .images:
            ["image", "prune", "--all", "--force"]
        case .containers:
            ["container", "prune", "--force"]
        case .volumes:
            ["volume", "prune", "--all", "--force"]
        case .buildCache:
            ["builder", "prune", "--all", "--force"]
        }
    }

    /// Volumes and containers can hold data that exists nowhere else.
    var mayHoldData: Bool {
        self == .volumes || self == .containers
    }
}

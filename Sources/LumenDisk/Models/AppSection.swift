import Foundation

enum AppSection: String, CaseIterable, Hashable, Identifiable, Sendable {
    case dashboard
    case browser
    case largeFiles
    case duplicates
    case cleanup
    case apps

    var id: String {
        rawValue
    }

    var title: String {
        switch self {
        case .dashboard:
            String(localized: "Overview")
        case .browser:
            String(localized: "Disk Map")
        case .largeFiles:
            String(localized: "Large Files")
        case .duplicates:
            String(localized: "Duplicates")
        case .cleanup:
            String(localized: "Cleanup")
        case .apps:
            String(localized: "Apps")
        }
    }

    var systemImage: String {
        switch self {
        case .dashboard:
            "rectangle.3.group"
        case .browser:
            "chart.pie"
        case .largeFiles:
            "doc.badge.arrow.up"
        case .duplicates:
            "doc.on.doc"
        case .cleanup:
            "sparkles"
        case .apps:
            "square.grid.2x2"
        }
    }
}

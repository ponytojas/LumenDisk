import Foundation

enum DependencyKind: String, Sendable {
    case javaScript
    case cocoaPods
    case carthage
    case swiftPackage
    case python
    case jvm
    case dart
    case packageManagerCache

    static func classify(directoryName: String) -> DependencyKind? {
        switch directoryName {
        case "node_modules":
            .javaScript
        case "Pods":
            .cocoaPods
        case "Carthage":
            .carthage
        case ".build", "DerivedData":
            .swiftPackage
        case ".venv", "venv":
            .python
        case ".gradle", ".m2":
            .jvm
        case ".pub-cache":
            .dart
        case ".npm", ".yarn", ".pnpm-store":
            .packageManagerCache
        default:
            nil
        }
    }

    var title: String {
        switch self {
        case .javaScript:
            String(localized: "JavaScript dependencies")
        case .cocoaPods:
            String(localized: "CocoaPods dependencies")
        case .carthage:
            String(localized: "Carthage dependencies")
        case .swiftPackage:
            String(localized: "Build dependencies")
        case .python:
            String(localized: "Python environment")
        case .jvm:
            String(localized: "JVM dependencies")
        case .dart:
            String(localized: "Dart dependencies")
        case .packageManagerCache:
            String(localized: "Package manager cache")
        }
    }

    var systemImage: String {
        switch self {
        case .packageManagerCache:
            "shippingbox.fill"
        default:
            "shippingbox.and.arrow.backward.fill"
        }
    }
}

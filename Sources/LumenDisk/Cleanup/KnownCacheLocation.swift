import Foundation

/// A folder that a developer tool fills with downloads or build products and recreates
/// when they are missing. Only locations that hold nothing else belong here: tool homes
/// that also keep settings or credentials (`~/.gradle`, `~/.m2`, `~/.cargo`) are listed
/// by their cache subfolder, never as a whole.
struct KnownCacheLocation: Sendable {
    let title: String
    /// Relative to the home folder.
    let relativePath: String
    let detail: String

    static let developerCaches: [KnownCacheLocation] = [
        KnownCacheLocation(
            title: String(localized: "Xcode DerivedData"),
            relativePath: "Library/Developer/Xcode/DerivedData",
            detail: String(localized: "Build products and indexes. Xcode rebuilds them.")
        ),
        KnownCacheLocation(
            title: String(localized: "Xcode caches"),
            relativePath: "Library/Caches/com.apple.dt.Xcode",
            detail: String(localized: "Xcode recreates them when it next opens.")
        ),
        KnownCacheLocation(
            title: String(localized: "Simulator caches"),
            relativePath: "Library/Developer/CoreSimulator/Caches",
            detail: String(localized: "Shared caches for the iOS simulators.")
        ),
        KnownCacheLocation(
            title: String(localized: "Swift Package Manager cache"),
            relativePath: "Library/Caches/org.swift.swiftpm",
            detail: String(localized: "Downloaded package repositories.")
        ),
        KnownCacheLocation(
            title: String(localized: "CocoaPods cache"),
            relativePath: "Library/Caches/CocoaPods",
            detail: String(localized: "Downloaded pods.")
        ),
        KnownCacheLocation(
            title: String(localized: "Carthage cache"),
            relativePath: "Library/Caches/org.carthage.CarthageKit",
            detail: String(localized: "Downloaded dependencies and build products.")
        ),
        KnownCacheLocation(
            title: String(localized: "Homebrew downloads"),
            relativePath: "Library/Caches/Homebrew",
            detail: String(localized: "Installers for packages that are already installed.")
        ),
        KnownCacheLocation(
            title: String(localized: "npm cache"),
            relativePath: ".npm/_cacache",
            detail: String(localized: "Downloaded packages.")
        ),
        KnownCacheLocation(
            title: String(localized: "Yarn cache"),
            relativePath: "Library/Caches/Yarn",
            detail: String(localized: "Downloaded packages.")
        ),
        KnownCacheLocation(
            title: String(localized: "pnpm store"),
            relativePath: "Library/pnpm/store",
            detail: String(localized: "Downloaded packages. Projects keep their own linked copies.")
        ),
        KnownCacheLocation(
            title: String(localized: "Bun cache"),
            relativePath: ".bun/install/cache",
            detail: String(localized: "Downloaded packages.")
        ),
        KnownCacheLocation(
            title: String(localized: "Deno cache"),
            relativePath: "Library/Caches/deno",
            detail: String(localized: "Downloaded modules.")
        ),
        KnownCacheLocation(
            title: String(localized: "Playwright browsers"),
            relativePath: "Library/Caches/ms-playwright",
            detail: String(localized: "Browsers downloaded for tests.")
        ),
        KnownCacheLocation(
            title: String(localized: "pip cache"),
            relativePath: "Library/Caches/pip",
            detail: String(localized: "Downloaded packages.")
        ),
        KnownCacheLocation(
            title: String(localized: "uv cache"),
            relativePath: ".cache/uv",
            detail: String(localized: "Downloaded packages and built wheels.")
        ),
        KnownCacheLocation(
            title: String(localized: "Poetry cache"),
            relativePath: "Library/Caches/pypoetry",
            detail: String(localized: "Downloaded packages.")
        ),
        KnownCacheLocation(
            title: String(localized: "Gradle caches"),
            relativePath: ".gradle/caches",
            detail: String(localized: "Downloaded dependencies and build cache.")
        ),
        KnownCacheLocation(
            title: String(localized: "Maven repository"),
            relativePath: ".m2/repository",
            detail: String(localized: "Downloaded dependencies.")
        ),
        KnownCacheLocation(
            title: String(localized: "Cargo registry cache"),
            relativePath: ".cargo/registry/cache",
            detail: String(localized: "Downloaded crates.")
        ),
        KnownCacheLocation(
            title: String(localized: "Cargo registry sources"),
            relativePath: ".cargo/registry/src",
            detail: String(localized: "Unpacked crates.")
        ),
        KnownCacheLocation(
            title: String(localized: "Go build cache"),
            relativePath: "Library/Caches/go-build",
            detail: String(localized: "Compiled packages.")
        ),
        KnownCacheLocation(
            title: String(localized: "Dart pub cache"),
            relativePath: ".pub-cache/hosted",
            detail: String(localized: "Downloaded packages.")
        ),
        KnownCacheLocation(
            title: String(localized: "JetBrains caches"),
            relativePath: "Library/Caches/JetBrains",
            detail: String(localized: "IDE indexes. Projects are indexed again when opened.")
        )
    ]
}

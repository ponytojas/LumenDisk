import Foundation
import Observation

/// The user's preferences. Without a `UserDefaults` they last only as long as the
/// object, which is what tests and previews want.
@MainActor
@Observable
final class AppSettings {
    /// Read by the app delegate, which outlives every window.
    nonisolated static let showsMenuBarItemKey = "showsMenuBarItem"

    private enum Key {
        static let excludedPaths = "cleanupExcludedPaths"
        static let deletesCachesDirectly = "deletesCachesDirectly"
        static let showsMenuBarItem = AppSettings.showsMenuBarItemKey
        static let lowSpaceThreshold = "lowSpaceThresholdGigabytes"
        static let lastShownPath = "lastShownScanPath"
        static let updatesAutomatically = "updatesScansAutomatically"
    }

    @ObservationIgnored
    private let defaults: UserDefaults?

    /// Folders Cleanup never suggests, along with everything inside them.
    private(set) var excludedPaths: [String] {
        didSet { defaults?.set(excludedPaths, forKey: Key.excludedPaths) }
    }

    /// Deletes caches and logs outright instead of moving them to the Bin.
    var deletesCachesDirectly: Bool {
        didSet { defaults?.set(deletesCachesDirectly, forKey: Key.deletesCachesDirectly) }
    }

    var showsMenuBarItem: Bool {
        didSet { defaults?.set(showsMenuBarItem, forKey: Key.showsMenuBarItem) }
    }

    /// Free space, in gigabytes, below which Lumen warns. Zero turns the warning off.
    var lowSpaceThresholdGigabytes: Int {
        didSet { defaults?.set(lowSpaceThresholdGigabytes, forKey: Key.lowSpaceThreshold) }
    }

    /// Keeps the scan on screen current as files change, without being asked.
    var updatesAutomatically: Bool {
        didSet { defaults?.set(updatesAutomatically, forKey: Key.updatesAutomatically) }
    }

    /// The scan on screen when the app was last used, shown again at launch.
    var lastShownPath: String? {
        didSet { defaults?.set(lastShownPath, forKey: Key.lastShownPath) }
    }

    init(defaults: UserDefaults? = nil) {
        self.defaults = defaults
        excludedPaths = defaults?.stringArray(forKey: Key.excludedPaths) ?? []
        deletesCachesDirectly = defaults?.bool(forKey: Key.deletesCachesDirectly) ?? false
        showsMenuBarItem = defaults?.bool(forKey: Key.showsMenuBarItem) ?? false
        lowSpaceThresholdGigabytes = defaults?.integer(forKey: Key.lowSpaceThreshold) ?? 0
        lastShownPath = defaults?.string(forKey: Key.lastShownPath)
        // On unless turned off: a preference never set reads as `false`.
        updatesAutomatically = defaults?.object(forKey: Key.updatesAutomatically) as? Bool ?? true
    }

    func isExcluded(_ path: String) -> Bool {
        excludedPaths.contains { path == $0 || path.hasPrefix($0 + "/") }
    }

    func exclude(_ path: String) {
        let normalized = Self.normalized(path)
        guard normalized.hasPrefix("/"), normalized != "/", !excludedPaths.contains(normalized)
        else { return }
        excludedPaths = (excludedPaths + [normalized]).sorted()
    }

    func removeExclusion(_ path: String) {
        excludedPaths.removeAll { $0 == path }
    }

    private static func normalized(_ path: String) -> String {
        var path = path
        while path.count > 1, path.hasSuffix("/") {
            path.removeLast()
        }
        return path
    }
}

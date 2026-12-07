import CoreServices
import Foundation
import Synchronization

/// Lists installed apps and what each one left in the user's Library.
struct AppInventory: Sendable {
    /// Folders that hold apps.
    let applicationDirectories: [String]
    /// The user's Library folder.
    let libraryPath: String

    static func standard(homePath: String) -> AppInventory {
        AppInventory(
            applicationDirectories: ["/Applications", FileNode.joinedPath(homePath, "Applications")],
            libraryPath: FileNode.joinedPath(homePath, "Library")
        )
    }

    /// Every app in the application folders and one level of subfolders, biggest first.
    func apps() -> [InstalledApp] {
        var bundlePaths: [String] = []
        for directory in applicationDirectories {
            for name in visibleNames(in: directory) {
                let path = FileNode.joinedPath(directory, name)
                if name.hasSuffix(".app") {
                    bundlePaths.append(path)
                } else {
                    bundlePaths += visibleNames(in: path)
                        .filter { $0.hasSuffix(".app") }
                        .map { FileNode.joinedPath(path, $0) }
                }
            }
        }

        let paths = bundlePaths
        let apps = Mutex<[InstalledApp]>([])
        DispatchQueue.concurrentPerform(iterations: paths.count) { index in
            if let app = Self.app(at: paths[index]) {
                apps.withLock { $0.append(app) }
            }
        }
        return apps.withLock { $0 }.sorted { ($0.byteCount, $1.name) > ($1.byteCount, $0.name) }
    }

    static func app(at path: String) -> InstalledApp? {
        // A symbolic link is measured as nothing, which also keeps aliases out.
        guard let measurement = DiskMeasurement.measure(path: path), measurement.byteCount > 0
        else { return nil }
        let url = URL(filePath: path, directoryHint: .isDirectory)
        let info = (try? Data(contentsOf: url.appending(path: "Contents/Info.plist")))
            .flatMap { try? PropertyListSerialization.propertyList(from: $0, format: nil) }
            as? [String: Any]

        return InstalledApp(
            path: path,
            name: String(FileNode.splitPath(path).name.dropLast(".app".count)),
            bundleIdentifier: info?["CFBundleIdentifier"] as? String,
            version: info?["CFBundleShortVersionString"] as? String,
            byteCount: measurement.byteCount,
            lastUsed: NSMetadataItem(url: url)?
                .value(forAttribute: kMDItemLastUsedDate as String) as? Date
        )
    }

    /// What `app` left in the Library, biggest first. Only exact matches on the app's
    /// identifier or name count: a folder that merely contains the name is left alone.
    func leftovers(of app: InstalledApp) -> [AppLeftover] {
        var found: [(path: String, location: String, byName: Bool)] = []
        func add(_ location: String, _ name: String, byName: Bool = false) {
            found.append((FileNode.joinedPath(FileNode.joinedPath(libraryPath, location), name), location, byName))
        }

        if let identifier = app.bundleIdentifier, Self.isUsableIdentifier(identifier) {
            add("Application Support", identifier)
            add("Caches", identifier)
            add("Preferences", "\(identifier).plist")
            add("Containers", identifier)
            add("Application Scripts", identifier)
            add("Saved Application State", "\(identifier).savedState")
            add("HTTPStorages", identifier)
            add("HTTPStorages", "\(identifier).binarycookies")
            add("WebKit", identifier)
            add("Cookies", "\(identifier).binarycookies")
            add("Logs", identifier)
            add("LaunchAgents", "\(identifier).plist")

            for name in visibleNames(in: FileNode.joinedPath(libraryPath, "Preferences/ByHost"))
            where name.hasPrefix("\(identifier).") && name.hasSuffix(".plist") {
                add("Preferences/ByHost", name)
            }
            for name in visibleNames(in: FileNode.joinedPath(libraryPath, "Group Containers"))
            where name == "group.\(identifier)" || name.hasSuffix(".\(identifier)") {
                add("Group Containers", name)
            }
        }
        if Self.isUsableName(app.name), app.name != app.bundleIdentifier {
            add("Application Support", app.name, byName: true)
            add("Caches", app.name, byName: true)
            add("Logs", app.name, byName: true)
        }

        return found
            .compactMap { item -> AppLeftover? in
                guard let measurement = DiskMeasurement.measure(path: item.path) else { return nil }
                return AppLeftover(
                    path: item.path,
                    location: item.location,
                    byteCount: measurement.byteCount,
                    isMatchedByName: item.byName
                )
            }
            .sorted { ($0.byteCount, $1.path) > ($1.byteCount, $0.path) }
    }

    /// An identifier specific enough to match on: reverse-DNS, with nothing that could
    /// reach outside the folder it is looked up in.
    static func isUsableIdentifier(_ identifier: String) -> Bool {
        identifier.count >= 5
            && identifier.contains(".")
            && !identifier.hasPrefix(".")
            && !identifier.contains("/")
            && !identifier.contains("..")
    }

    static func isUsableName(_ name: String) -> Bool {
        name.count >= 3 && !name.hasPrefix(".") && !name.contains("/")
    }

    private func visibleNames(in path: String) -> [String] {
        ((try? FileManager.default.contentsOfDirectory(atPath: path)) ?? [])
            .filter { !$0.hasPrefix(".") }
    }
}

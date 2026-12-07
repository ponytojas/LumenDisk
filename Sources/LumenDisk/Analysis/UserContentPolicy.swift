import Foundation

/// Tells the folders that hold what a person made or downloaded from the ones apps and
/// the system manage, where nothing should be suggested for removal file by file.
enum UserContentPolicy {
    static let bundleExtensions: Set<String> = [
        "app", "appex", "bundle", "framework", "kext", "photoslibrary", "plugin", "xcarchive",
        "xcframework"
    ]
    private static let homeDirectoryNames: Set<String> = ["Library", "Applications"]
    private static let systemDirectoryNames: Set<String> = [
        "Applications", "Library", "System", "bin", "cores", "opt", "private", "sbin", "usr"
    ]

    static func isBundle(named name: String) -> Bool {
        bundleExtensions.contains((name as NSString).pathExtension.lowercased())
    }

    /// Whether `child`, a visible folder inside `parent`, is worth looking into.
    static func shouldDescend(into child: FileNode, parent: FileNode, homePath: String) -> Bool {
        if isBundle(named: child.name) {
            return false
        }
        if parent.parentPath.isEmpty, parent.name == "/" {
            return !systemDirectoryNames.contains(child.name)
        }
        if homeDirectoryNames.contains(child.name) {
            return parent.path != homePath
        }
        return true
    }
}

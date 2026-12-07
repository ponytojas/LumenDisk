import Foundation

struct InstalledApp: Identifiable, Equatable, Sendable {
    let path: String
    /// The name Finder shows, without the extension.
    let name: String
    let bundleIdentifier: String?
    let version: String?
    let byteCount: Int64
    let lastUsed: Date?

    var id: String {
        path
    }

    var url: URL {
        URL(filePath: path, directoryHint: .isDirectory)
    }
}

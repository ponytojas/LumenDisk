import Foundation

/// Something an app left in the user's Library: settings, caches, saved state.
struct AppLeftover: Identifiable, Equatable, Sendable {
    let path: String
    /// The Library folder it is in, such as "Application Support".
    let location: String
    let byteCount: Int64
    /// Found by the app's name rather than its identifier. Names are less certain, so
    /// these are not selected by default.
    let isMatchedByName: Bool

    var id: String {
        path
    }

    var name: String {
        FileNode.splitPath(path).name
    }

    var url: URL {
        URL(filePath: path)
    }
}

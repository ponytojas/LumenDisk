import Foundation

/// One of the biggest files of a scan.
struct LargeFile: Identifiable, Equatable, Sendable {
    let parentPath: String
    let name: String
    let byteCount: Int64
    /// Seconds since 1970, or 0 when unknown.
    let lastModified: Int64
    let category: FileCategory

    var id: String {
        path
    }

    var path: String {
        FileNode.joinedPath(parentPath, name)
    }

    var url: URL {
        URL(filePath: path, directoryHint: .notDirectory)
    }

    var lastModifiedDate: Date? {
        lastModified > 0 ? Date(timeIntervalSince1970: TimeInterval(lastModified)) : nil
    }
}

import Darwin
import Foundation

/// One copy among several files with identical contents.
struct DuplicateFile: Identifiable, Equatable, Sendable {
    let path: String
    /// Space this copy takes on disk.
    let byteCount: Int64
    /// When it was last changed, as of the moment its contents were compared.
    var lastModified: Int64
    /// Copies with the same value share their storage: they are APFS clones of each
    /// other, and removing one of them frees nothing while another is left.
    var cloneID: UInt64?
    /// Its length when its contents were compared.
    var length: Int64 = 0

    var id: String {
        path
    }

    var name: String {
        FileNode.splitPath(path).name
    }

    var parentPath: String {
        FileNode.splitPath(path).parentPath
    }

    var url: URL {
        URL(filePath: path, directoryHint: .notDirectory)
    }

    /// Whether the file on disk is still the one that was compared. A file edited
    /// since then is no longer known to be a copy of anything.
    var isUnchanged: Bool {
        var metadata = stat()
        return lstat(path, &metadata) == 0
            && metadata.st_mode & S_IFMT == S_IFREG
            && Int64(metadata.st_size) == length
            && Int64(metadata.st_mtimespec.tv_sec) == lastModified
    }

    var lastModifiedDate: Date? {
        lastModified > 0 ? Date(timeIntervalSince1970: TimeInterval(lastModified)) : nil
    }
}

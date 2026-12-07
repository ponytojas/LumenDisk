import Darwin
import Foundation

/// Sizes one item on disk, for things that are not part of a scan.
enum DiskMeasurement {
    /// Size and newest modification of a file or folder. Symbolic links are skipped:
    /// following one could measure, and later remove, something stored elsewhere.
    static func measure(path: String) -> (byteCount: Int64, lastModified: Int64)? {
        var metadata = stat()
        guard lstat(path, &metadata) == 0 else { return nil }

        switch metadata.st_mode & S_IFMT {
        case S_IFDIR:
            guard let result = try? DependencyFolderSizer().measure(
                at: URL(filePath: path, directoryHint: .isDirectory),
                isCancelled: { false }
            ) else { return nil }
            return (result.byteCount, result.lastModified)
        case S_IFREG:
            return (Int64(metadata.st_blocks) * 512, Int64(metadata.st_mtimespec.tv_sec))
        default:
            return nil
        }
    }
}

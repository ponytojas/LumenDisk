import Foundation

/// A finished scan kept in memory, so returning to a location shows it at once instead
/// of walking the disk again.
struct ScanRecord: Identifiable, Sendable {
    let id = UUID()
    let url: URL
    /// The folder's name as Finder shows it.
    let title: String
    var root: FileNode
    let inaccessibleCount: Int
    /// When the scan was taken, or last brought up to date.
    var date: Date
    /// Names of the folders opened below the root, to return to the same place.
    var navigationNames: [String] = []
    /// Where the filesystem's history stood when the scan started, to update it later.
    var checkpoint: ScanCheckpoint?
    /// When the earlier scan kept for comparison was taken, if there is one.
    var baselineDate: Date?

    var itemCount: Int {
        root.indexedFileCount + root.indexedDirectoryCount
    }
}

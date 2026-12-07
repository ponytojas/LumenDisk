import Foundation

/// What the last cleanup did, shown until the next one.
struct CleanupOutcome: Sendable {
    /// Items now in the Bin, which can still be put back.
    let movedCount: Int
    /// Items deleted for good.
    let deletedCount: Int
    let byteCount: Int64
    /// Titles of the items that could not be removed.
    let failedTitles: [String]

    var removedCount: Int {
        movedCount + deletedCount
    }
}

import Foundation

/// How far an update has got.
struct ScanUpdateProgress: Equatable, Sendable {
    /// The folders the system's history names as changed; zero until it has been read.
    var changedDirectoryCount = 0
    /// The folders read again so far.
    var refreshedDirectoryCount = 0
    var currentPath = ""
    /// The update ran to its end, and these are its final counts.
    var isComplete = false

    /// From 0 to 1, or `nil` while there is nothing to measure against.
    var fraction: Double? {
        if isComplete { return 1 }
        guard changedDirectoryCount > 0 else { return nil }
        return min(1, Double(refreshedDirectoryCount) / Double(changedDirectoryCount))
    }
}

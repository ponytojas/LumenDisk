import Foundation
import Observation

/// What the overview works out from the scan in memory. Both come from the index, so
/// they cost no disk access.
@MainActor
@Observable
final class DashboardModel {
    static let largestFileCount = 6

    /// The whole scan split by kind of file.
    private(set) var typeShares: [FileTypeShare] = []
    private(set) var largestFiles: [LargeFile] = []

    /// What the current summary was made from, so showing the screen again costs nothing.
    @ObservationIgnored
    private var shownKey: Key?

    struct Key: Hashable {
        let scanID: UUID?
        let byteCount: Int64
    }

    func key(scanID: UUID?, root: FileNode?) -> Key {
        Key(scanID: scanID, byteCount: root?.byteCount ?? 0)
    }

    func show(root: FileNode?, scanID: UUID?) async {
        let key = key(scanID: scanID, root: root)
        guard key != shownKey else { return }
        guard let root else {
            typeShares = []
            largestFiles = []
            shownKey = key
            return
        }

        let limit = Self.largestFileCount
        let summary = await Task.detached(priority: .userInitiated) {
            var finder = LargeFileFinder()
            finder.limit = limit
            return (FileTypeBreakdown.shares(of: root), finder.largestFiles(in: root))
        }.value
        // Another scan may have come on screen while this ran; its summary wins.
        guard !Task.isCancelled else { return }
        typeShares = summary.0
        largestFiles = summary.1
        shownKey = key
    }
}

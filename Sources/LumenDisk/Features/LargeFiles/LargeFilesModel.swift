import Foundation
import Observation

@MainActor
@Observable
final class LargeFilesModel {
    var age = LargeFileFinder.Age.any
    var category: FileCategory?
    private(set) var files: [LargeFile] = []
    private(set) var isSearching = false

    /// What the current list was made from, so showing the screen again costs nothing.
    @ObservationIgnored
    private var shownKey: Key?

    struct Key: Hashable {
        let scanID: UUID?
        let byteCount: Int64
        let age: LargeFileFinder.Age
        let category: FileCategory?
    }

    func key(scanID: UUID?, root: FileNode?) -> Key {
        Key(scanID: scanID, byteCount: root?.byteCount ?? 0, age: age, category: category)
    }

    var totalByteCount: Int64 {
        files.reduce(0) { $0 + $1.byteCount }
    }

    /// Lists the largest files of `root` under the current filters.
    func show(root: FileNode?, scanID: UUID?) async {
        let key = key(scanID: scanID, root: root)
        guard key != shownKey else { return }
        guard let root else {
            files = []
            shownKey = key
            return
        }

        isSearching = true
        let finder = LargeFileFinder(age: age, category: category)
        let found = await Task.detached(priority: .userInitiated) {
            finder.largestFiles(in: root)
        }.value
        // The filters may have changed while this ran; the newer request wins.
        guard key == self.key(scanID: scanID, root: root) else { return }
        files = found
        shownKey = key
        isSearching = false
    }

    func didRemove(path: String) {
        files.removeAll { $0.path == path }
        // The scan changed with it; the list is still right, so keep it.
        shownKey = nil
    }
}

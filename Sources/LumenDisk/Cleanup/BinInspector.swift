import Foundation

/// The user's Bin on the startup disk.
struct BinInspector: Sendable {
    let path: String

    init(homePath: String) {
        path = FileNode.joinedPath(homePath, ".Trash")
    }

    /// How much the Bin holds, or `nil` when it is empty or macOS will not let Lumen look.
    func contents() -> (itemCount: Int, byteCount: Int64)? {
        guard let names = itemNames, !names.isEmpty else { return nil }
        let byteCount = names.reduce(Int64(0)) { total, name in
            total + (DiskMeasurement.measure(path: FileNode.joinedPath(path, name))?.byteCount ?? 0)
        }
        return (names.count, byteCount)
    }

    /// Deletes everything in the Bin. Returns how many items could not be deleted.
    func empty() -> Int {
        (itemNames ?? []).count { name in
            (try? FileManager.default.removeItem(atPath: FileNode.joinedPath(path, name))) == nil
        }
    }

    private var itemNames: [String]? {
        (try? FileManager.default.contentsOfDirectory(atPath: path))?
            .filter { $0 != ".DS_Store" }
    }
}

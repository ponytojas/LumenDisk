import Foundation

/// A scan the overview can reopen, in memory or saved on disk.
struct RecentScan: Identifiable, Equatable {
    let path: String
    let title: String
    let date: Date
    let byteCount: Int64
    /// The size the folder had in the earlier scan kept for comparison.
    var baselineByteCount: Int64?
    var baselineDate: Date?

    var id: String {
        path
    }

    var url: URL {
        URL(filePath: path, directoryHint: .isDirectory)
    }

    /// How much the folder changed since the earlier scan, when there is one.
    var growth: Int64? {
        guard let baselineByteCount, baselineByteCount != byteCount else { return nil }
        return byteCount - baselineByteCount
    }

    /// Scans in memory and on disk as one list, most recent first. A scan in memory
    /// is the newer of the two: items removed from it are already gone.
    static func merging(records: [ScanRecord], entries: [ScanStore.Entry]) -> [RecentScan] {
        var scans: [String: RecentScan] = [:]
        for entry in entries {
            scans[entry.path] = RecentScan(
                path: entry.path,
                title: entry.title,
                date: entry.date,
                byteCount: entry.byteCount,
                baselineByteCount: entry.baselineByteCount,
                baselineDate: entry.baselineDate
            )
        }
        for record in records {
            let saved = scans[record.url.path]
            scans[record.url.path] = RecentScan(
                path: record.url.path,
                title: record.title,
                date: record.date,
                byteCount: record.root.byteCount,
                baselineByteCount: saved?.baselineByteCount,
                baselineDate: saved?.baselineDate
            )
        }
        return scans.values.sorted { ($0.date, $0.path) > ($1.date, $1.path) }
    }
}

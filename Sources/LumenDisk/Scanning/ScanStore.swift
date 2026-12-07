import CryptoKit
import Foundation

/// Keeps finished scans on disk so they are there at the next launch, one earlier scan
/// of each location to compare against, and the size each location had day by day.
actor ScanStore {
    /// What is known about a saved scan without opening it.
    struct Entry: Codable, Identifiable, Sendable {
        let path: String
        var title: String
        var date: Date
        var byteCount: Int64
        var itemCount: Int
        var inaccessibleCount: Int
        var checkpoint: ScanCheckpoint?
        var baselineDate: Date?
        /// The size the folder had in the scan kept for comparison.
        var baselineByteCount: Int64?
        /// The folder's size on each day it was scanned. Optional because entries
        /// written before it existed have none.
        var sizeHistory: [ScanSizeSample]?

        var id: String {
            path
        }

        var url: URL {
            URL(filePath: path, directoryHint: .isDirectory)
        }
    }

    /// The scan kept for comparison is replaced only once it is this old, so scanning
    /// twice in a row still compares against something meaningful.
    static let baselineMinimumAge: TimeInterval = 86_400
    static let maximumEntryCount = 8

    static var standard: ScanStore? {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            .map { ScanStore(directory: $0.appending(path: "LumenDisk/Scans", directoryHint: .isDirectory)) }
    }

    let directory: URL
    private var cachedEntries: [Entry]?

    init(directory: URL) {
        self.directory = directory
    }

    /// Saved scans, most recent first.
    func entries() -> [Entry] {
        if let cachedEntries { return cachedEntries }
        let entries = (try? Data(contentsOf: indexURL))
            .flatMap { try? JSONDecoder().decode([Entry].self, from: $0) } ?? []
        cachedEntries = entries
        return entries
    }

    /// Saves `record`, replacing the scan of the same folder, and returns its entry.
    @discardableResult
    func save(_ record: ScanRecord) throws -> Entry {
        // The index lists everything on the disk by name; keep it to this user.
        try FileManager.default.createDirectory(
            at: directory,
            withIntermediateDirectories: true,
            attributes: [.posixPermissions: 0o700]
        )
        let path = record.url.path
        var entries = entries()
        let existing = entries.first { $0.path == path }

        var baselineDate = existing?.baselineDate
        var baselineByteCount = existing?.baselineByteCount
        // Saving the same scan again, after items were removed from it, replaces it.
        if let existing, existing.date < record.date,
           Self.replacesBaseline(from: baselineDate, with: existing.date, savingAt: record.date) {
            try? FileManager.default.removeItem(at: baselineURL(forPath: path))
            try FileManager.default.moveItem(
                at: archiveURL(forPath: path),
                to: baselineURL(forPath: path)
            )
            baselineDate = existing.date
            baselineByteCount = existing.byteCount
        }

        try FileNodeArchive.encode(record.root).write(to: archiveURL(forPath: path), options: .atomic)
        let entry = Entry(
            path: path,
            title: record.title,
            date: record.date,
            byteCount: record.root.byteCount,
            itemCount: record.itemCount,
            inaccessibleCount: record.inaccessibleCount,
            checkpoint: record.checkpoint,
            baselineDate: baselineDate,
            baselineByteCount: baselineByteCount,
            sizeHistory: ScanSizeSample.recording(
                record.root.byteCount,
                on: record.date,
                in: existing?.sizeHistory ?? []
            )
        )
        entries.removeAll { $0.path == path }
        entries.insert(entry, at: 0)
        for dropped in entries.dropFirst(Self.maximumEntryCount) {
            removeFiles(forPath: dropped.path)
        }
        try writeIndex(Array(entries.prefix(Self.maximumEntryCount)))
        return entry
    }

    /// Whether the saved scan, taken at `savedDate`, becomes the one to compare with
    /// now that a newer one is being saved. It does when there is none yet, and
    /// otherwise on the first save of a later day, once the one kept is a day old. A
    /// scan that live updates save every few minutes is then compared with how it was
    /// at the end of the day before, not for ever with the first scan taken.
    static func replacesBaseline(
        from baselineDate: Date?,
        with savedDate: Date,
        savingAt date: Date,
        calendar: Calendar = .current
    ) -> Bool {
        guard let baselineDate else { return true }
        return calendar.startOfDay(for: savedDate) < calendar.startOfDay(for: date)
            && date.timeIntervalSince(baselineDate) >= baselineMinimumAge
    }

    func load(path: String) throws -> ScanRecord {
        guard let entry = entries().first(where: { $0.path == path }) else {
            throw CocoaError(.fileNoSuchFile)
        }
        let root = try FileNodeArchive.decode(Data(contentsOf: archiveURL(forPath: path)))
        var record = ScanRecord(
            url: entry.url,
            title: entry.title,
            root: root,
            inaccessibleCount: entry.inaccessibleCount,
            date: entry.date
        )
        record.checkpoint = entry.checkpoint
        record.baselineDate = entry.baselineDate
        return record
    }

    /// The earlier scan of `path` kept for comparison.
    func loadBaseline(path: String) throws -> FileNode {
        try FileNodeArchive.decode(Data(contentsOf: baselineURL(forPath: path)))
    }

    func remove(path: String) {
        removeFiles(forPath: path)
        try? writeIndex(entries().filter { $0.path != path })
    }

    private var indexURL: URL {
        directory.appending(path: "index.json")
    }

    private func archiveURL(forPath path: String) -> URL {
        directory.appending(path: "\(Self.fileName(forPath: path)).lumenscan")
    }

    private func baselineURL(forPath path: String) -> URL {
        directory.appending(path: "\(Self.fileName(forPath: path)).baseline.lumenscan")
    }

    private func removeFiles(forPath path: String) {
        try? FileManager.default.removeItem(at: archiveURL(forPath: path))
        try? FileManager.default.removeItem(at: baselineURL(forPath: path))
    }

    private func writeIndex(_ entries: [Entry]) throws {
        try JSONEncoder().encode(entries).write(to: indexURL, options: .atomic)
        cachedEntries = entries
    }

    private static func fileName(forPath path: String) -> String {
        SHA256.hash(data: Data(path.utf8)).prefix(12).map { String(format: "%02x", $0) }.joined()
    }
}

import Foundation

/// Time Machine's local snapshots of the startup disk. macOS does not say how much
/// space each one holds.
enum SnapshotInspector {
    private static let tmutil = URL(filePath: "/usr/bin/tmutil")

    /// Date stamps of the snapshots, oldest first, such as "2026-03-01-101500".
    static func snapshotDates() -> [String] {
        guard let output = ProcessRunner.run(
            tmutil,
            arguments: ["listlocalsnapshotdates", "/"],
            timeout: 10
        ), output.status == 0
        else { return [] }
        return parseDates(String(decoding: output.standardOutput, as: UTF8.self))
    }

    static func parseDates(_ output: String) -> [String] {
        output.split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { date(fromStamp: $0) != nil }
            .sorted()
    }

    static func date(fromStamp stamp: String) -> Date? {
        guard stamp.count == 17 else { return nil }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd-HHmmss"
        return formatter.date(from: stamp)
    }

    static func delete(stamp: String) -> Bool {
        guard date(fromStamp: stamp) != nil else { return false }
        return ProcessRunner.run(tmutil, arguments: ["deletelocalsnapshots", stamp], timeout: 120)?
            .status == 0
    }
}

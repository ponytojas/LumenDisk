import Foundation

/// The size a scanned folder had on one day.
struct ScanSizeSample: Codable, Equatable, Identifiable, Sendable {
    static let maximumCount = 90

    /// The start of the day the scan was taken.
    let day: Date
    var byteCount: Int64

    var id: Date {
        day
    }

    /// `samples` with a scan of `byteCount` taken on `date`. A day keeps its latest
    /// scan, and the oldest days go once there are more than `maximumCount`.
    static func recording(
        _ byteCount: Int64,
        on date: Date,
        in samples: [ScanSizeSample],
        calendar: Calendar = .current
    ) -> [ScanSizeSample] {
        let day = calendar.startOfDay(for: date)
        var samples = samples.filter { $0.day != day }
        samples.append(ScanSizeSample(day: day, byteCount: byteCount))
        samples.sort { $0.day < $1.day }
        return Array(samples.suffix(maximumCount))
    }
}

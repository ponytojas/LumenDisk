import Foundation
import Observation

/// What Lumen has seen and done over time: the startup disk's free space day by day,
/// and how much has been removed with the app. Without a `UserDefaults` it lasts only
/// as long as the object, which is what tests and previews want.
@MainActor
@Observable
final class UsageStatistics {
    static let maximumSampleCount = 90
    /// A day's reading is replaced only when free space moved by this much, so a
    /// reading taken every minute does not mean a write every minute.
    static let minimumChange: Int64 = 100_000_000

    private static let key = "usageStatistics"

    private struct Stored: Codable {
        var samples: [FreeSpaceSample] = []
        var removedByteCount: Int64 = 0
        var removedItemCount = 0
        var firstRemovalDate: Date?
    }

    @ObservationIgnored
    private let defaults: UserDefaults?
    private var stored: Stored {
        didSet {
            defaults?.set(try? JSONEncoder().encode(stored), forKey: Self.key)
        }
    }

    init(defaults: UserDefaults? = nil) {
        self.defaults = defaults
        stored = defaults?.data(forKey: Self.key)
            .flatMap { try? JSONDecoder().decode(Stored.self, from: $0) } ?? Stored()
    }

    /// One reading per day, oldest first.
    var samples: [FreeSpaceSample] {
        stored.samples
    }

    /// Everything removed with Lumen, whether it went to the Bin or was deleted.
    var removedByteCount: Int64 {
        stored.removedByteCount
    }

    var removedItemCount: Int {
        stored.removedItemCount
    }

    var firstRemovalDate: Date? {
        stored.firstRemovalDate
    }

    /// How free space changed between the first day on record and the last.
    var freeSpaceChange: (byteCount: Int64, since: Date)? {
        guard let first = samples.first, let last = samples.last, first.day != last.day
        else { return nil }
        return (last.availableByteCount - first.availableByteCount, first.day)
    }

    func recordFreeSpace(_ availableByteCount: Int64, now: Date = .now, calendar: Calendar = .current) {
        let day = calendar.startOfDay(for: now)
        var samples = stored.samples
        if let last = samples.last, last.day == day {
            guard abs(last.availableByteCount - availableByteCount) >= Self.minimumChange else { return }
            samples[samples.count - 1].availableByteCount = availableByteCount
        } else {
            // A clock set back would put a day out of order; drop what comes after it.
            samples.removeAll { $0.day >= day }
            samples.append(FreeSpaceSample(day: day, availableByteCount: availableByteCount))
        }
        stored.samples = Array(samples.suffix(Self.maximumSampleCount))
    }

    func recordRemoval(itemCount: Int, byteCount: Int64, now: Date = .now) {
        guard itemCount > 0 else { return }
        var next = stored
        next.removedItemCount += itemCount
        next.removedByteCount += max(0, byteCount)
        next.firstRemovalDate = next.firstRemovalDate ?? now
        stored = next
    }
}

import Foundation
import Testing
@testable import LumenDisk

@MainActor
struct UsageStatisticsTests {
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        return calendar
    }()
    /// Midday, so adding hours stays within the day.
    private let start = Date(timeIntervalSince1970: 1_700_049_600)

    private func day(_ offset: Int) -> Date {
        start + TimeInterval(offset) * 86_400
    }

    @Test
    func keepsOneReadingOfFreeSpacePerDay() {
        let statistics = UsageStatistics()
        #expect(statistics.freeSpaceChange == nil)

        statistics.recordFreeSpace(50_000_000_000, now: day(0), calendar: calendar)
        // A reading that barely moved is not worth another write.
        statistics.recordFreeSpace(50_010_000_000, now: day(0) + 3_600, calendar: calendar)
        #expect(statistics.samples.map(\.availableByteCount) == [50_000_000_000])
        #expect(statistics.freeSpaceChange == nil)

        // One that moved replaces the day's reading instead of adding another.
        statistics.recordFreeSpace(48_000_000_000, now: day(0) + 7_200, calendar: calendar)
        #expect(statistics.samples.map(\.availableByteCount) == [48_000_000_000])

        statistics.recordFreeSpace(45_000_000_000, now: day(2), calendar: calendar)
        #expect(statistics.samples.count == 2)
        #expect(statistics.samples.map(\.day) == [day(0), day(2)].map(calendar.startOfDay(for:)))
        let change = statistics.freeSpaceChange
        #expect(change?.byteCount == -3_000_000_000)
        #expect(change?.since == calendar.startOfDay(for: day(0)))
    }

    @Test
    func forgetsTheOldestDaysAndSurvivesAClockSetBack() {
        let statistics = UsageStatistics()
        for offset in 0..<(UsageStatistics.maximumSampleCount + 10) {
            statistics.recordFreeSpace(Int64(offset) * 1_000_000_000, now: day(offset), calendar: calendar)
        }
        #expect(statistics.samples.count == UsageStatistics.maximumSampleCount)
        #expect(statistics.samples.first?.availableByteCount == 10_000_000_000)

        // Days after the new "today" would be out of order; they go.
        statistics.recordFreeSpace(1, now: day(50), calendar: calendar)
        #expect(statistics.samples.last?.day == calendar.startOfDay(for: day(50)))
        #expect(statistics.samples.map(\.day) == statistics.samples.map(\.day).sorted())
    }

    @Test
    func addsUpWhatWasRemovedAndRemembersItBetweenLaunches() throws {
        let suiteName = "lumen-tests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let statistics = UsageStatistics(defaults: defaults)
        #expect(statistics.removedItemCount == 0)
        #expect(statistics.firstRemovalDate == nil)

        statistics.recordRemoval(itemCount: 0, byteCount: 0, now: day(0))
        #expect(statistics.firstRemovalDate == nil)
        statistics.recordRemoval(itemCount: 2, byteCount: 3_000, now: day(1))
        statistics.recordRemoval(itemCount: 1, byteCount: 500, now: day(4))
        statistics.recordFreeSpace(9_000_000_000, now: day(4), calendar: calendar)

        let reopened = UsageStatistics(defaults: defaults)
        #expect(reopened.removedItemCount == 3)
        #expect(reopened.removedByteCount == 3_500)
        #expect(reopened.firstRemovalDate == day(1))
        #expect(reopened.samples == statistics.samples)
    }
}

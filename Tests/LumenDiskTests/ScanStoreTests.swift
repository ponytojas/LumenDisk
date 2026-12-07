import Foundation
import Testing
@testable import LumenDisk

struct ScanStoreTests {
    @Test
    func aSavedScanComesBackWithWhatWasKnownAboutIt() async throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let store = ScanStore(directory: folder.url.appending(path: "store"))
        var record = record(path: "/Users/me/dev", bytes: 500, date: .now)
        record.checkpoint = ScanCheckpoint(eventID: 42, volumeUUID: "volume")

        try await store.save(record)
        let entries = await store.entries()
        let loaded = try await store.load(path: "/Users/me/dev")

        #expect(entries.map(\.path) == ["/Users/me/dev"])
        #expect(entries.first?.byteCount == 500)
        #expect(loaded.root.byteCount == 500)
        #expect(loaded.title == "dev")
        #expect(loaded.inaccessibleCount == 3)
        #expect(loaded.checkpoint == record.checkpoint)
        #expect(loaded.baselineDate == nil)

        // A second store on the same folder reads what the first one wrote.
        let reopened = ScanStore(directory: folder.url.appending(path: "store"))
        #expect(await reopened.entries().map(\.path) == ["/Users/me/dev"])
    }

    @Test
    func keepsAnEarlierScanToCompareAgainst() async throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let store = ScanStore(directory: folder.url.appending(path: "store"))
        let start = Date(timeIntervalSince1970: 1_700_000_000)

        try await store.save(record(path: "/a", bytes: 100, date: start))
        // The first earlier scan is kept, however recent.
        var entry = try await store.save(record(path: "/a", bytes: 200, date: start + 60))
        #expect(entry.baselineDate == start)
        #expect(entry.baselineByteCount == 100)
        #expect(try await store.loadBaseline(path: "/a").byteCount == 100)

        // Scanning again soon after keeps comparing against the same one.
        entry = try await store.save(record(path: "/a", bytes: 300, date: start + 120))
        #expect(entry.baselineDate == start)
        #expect(entry.baselineByteCount == 100)
        #expect(try await store.loadBaseline(path: "/a").byteCount == 100)

        // A day later, the scan being replaced is old enough to become the reference.
        entry = try await store.save(record(path: "/a", bytes: 400, date: start + 90_000))
        #expect(entry.baselineDate == start + 120)
        #expect(entry.baselineByteCount == 300)
        #expect(try await store.loadBaseline(path: "/a").byteCount == 300)
        #expect(try await store.load(path: "/a").root.byteCount == 400)
    }

    @Test
    func keepsTheSizeOfEachDayAFolderWasScanned() async throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let store = ScanStore(directory: folder.url.appending(path: "store"))
        let calendar = Calendar.current
        let firstDay = calendar.startOfDay(for: Date(timeIntervalSince1970: 1_700_000_000))
        let secondDay = try #require(calendar.date(byAdding: .day, value: 1, to: firstDay))

        try await store.save(record(path: "/a", bytes: 100, date: firstDay + 3_600))
        try await store.save(record(path: "/a", bytes: 150, date: firstDay + 7_200))
        let entry = try await store.save(record(path: "/a", bytes: 400, date: secondDay + 60))
        // Another folder has a history of its own.
        let other = try await store.save(record(path: "/b", bytes: 7, date: secondDay + 90))

        // A day keeps its latest scan.
        #expect(entry.sizeHistory == [
            ScanSizeSample(day: firstDay, byteCount: 150),
            ScanSizeSample(day: secondDay, byteCount: 400)
        ])
        #expect(other.sizeHistory == [ScanSizeSample(day: secondDay, byteCount: 7)])
        // It is read back from disk with the rest of the entry.
        let reopened = ScanStore(directory: folder.url.appending(path: "store"))
        #expect(await reopened.entries().first { $0.path == "/a" }?.sizeHistory?.count == 2)
    }

    @Test
    func aSizeHistoryIsBoundedAndInOrder() {
        let calendar = Calendar.current
        let start = calendar.startOfDay(for: Date(timeIntervalSince1970: 1_700_000_000))
        var samples: [ScanSizeSample] = []
        for index in (0..<(ScanSizeSample.maximumCount + 5)).reversed() {
            let date = calendar.date(byAdding: .day, value: index, to: start) ?? start
            samples = ScanSizeSample.recording(Int64(index), on: date, in: samples)
        }

        #expect(samples.count == ScanSizeSample.maximumCount)
        #expect(samples.map(\.day) == samples.map(\.day).sorted())
        #expect(samples.first?.byteCount == 5)
    }

    @Test
    func dropsTheOldestScansBeyondItsLimit() async throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let directory = folder.url.appending(path: "store")
        let store = ScanStore(directory: directory)

        for index in 0...ScanStore.maximumEntryCount {
            try await store.save(record(path: "/scan-\(index)", bytes: 1, date: .now))
        }

        let paths = await store.entries().map(\.path)
        #expect(paths.count == ScanStore.maximumEntryCount)
        #expect(paths.first == "/scan-\(ScanStore.maximumEntryCount)")
        #expect(!paths.contains("/scan-0"))
        let files = try FileManager.default.contentsOfDirectory(atPath: directory.path)
        #expect(files.count == ScanStore.maximumEntryCount + 1)

        await store.remove(path: "/scan-1")
        #expect(await !store.entries().map(\.path).contains("/scan-1"))
    }

    @Test
    func theReferenceMovesOnForAScanSavedSeveralTimesADay() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "UTC"))
        let morning = Date(timeIntervalSince1970: TimeInterval(19_675 * 86_400 + 9 * 3_600))
        let hour: TimeInterval = 3_600
        func replaces(from baseline: Date?, with saved: Date, at date: Date) -> Bool {
            ScanStore.replacesBaseline(from: baseline, with: saved, savingAt: date, calendar: calendar)
        }

        // Live updates save the scan on screen again and again, never a day apart.
        #expect(replaces(from: nil, with: morning, at: morning + 12 * hour))
        // Later the same day: the reference stays.
        #expect(!replaces(from: morning, with: morning + 12 * hour, at: morning + 13 * hour))
        // The first save of the next day, with a reference a day old: yesterday's
        // last state takes its place.
        #expect(replaces(from: morning, with: morning + 13 * hour, at: morning + 24 * hour))
        // A reference that is not a day old yet is kept past midnight.
        #expect(!replaces(from: morning + 13 * hour, with: morning + 14 * hour, at: morning + 16 * hour))
    }

    private func record(path: String, bytes: Int64, date: Date) -> ScanRecord {
        ScanRecord(
            url: URL(filePath: path, directoryHint: .isDirectory),
            title: FileNode.splitPath(path).name,
            root: .testDirectory(path: path, children: [.testFile(path: "\(path)/file", bytes: bytes)]),
            inaccessibleCount: 3,
            date: date
        )
    }
}

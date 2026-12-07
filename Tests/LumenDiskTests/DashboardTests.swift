import Foundation
import Testing
@testable import LumenDisk

@MainActor
struct DashboardTests {
    @Test
    func summarisesTheScanByKindAndBiggestFiles() async throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        try folder.write("movies/film.mp4", bytes: 600_000)
        try folder.write("movies/clip.mov", bytes: 200_000)
        try folder.write("notes.txt", bytes: 9_000)
        for index in 0..<8 {
            try folder.write("photos/\(index).jpg", bytes: 20_000 + index * 10_000)
        }
        let root = try await DiskScanner().scan(url: folder.url) { _ in }
        let scanID = UUID()
        let dashboard = DashboardModel()

        await dashboard.show(root: root, scanID: scanID)

        #expect(dashboard.largestFiles.count == DashboardModel.largestFileCount)
        #expect(dashboard.largestFiles.prefix(3).map(\.name) == ["film.mp4", "clip.mov", "7.jpg"])
        #expect(dashboard.typeShares.first?.category == .video)
        #expect(dashboard.typeShares.reduce(0) { $0 + $1.byteCount } == root.byteCount)

        // With no scan there is nothing to show.
        await dashboard.show(root: nil, scanID: nil)
        #expect(dashboard.largestFiles.isEmpty)
        #expect(dashboard.typeShares.isEmpty)
    }

    @Test
    func listsScansInMemoryAndOnDiskOnceEachNewestFirst() {
        let start = Date(timeIntervalSince1970: 1_700_000_000)
        let entries = [
            ScanStore.Entry(
                path: "/a", title: "a", date: start, byteCount: 500, itemCount: 1,
                inaccessibleCount: 0, baselineDate: start - 90_000, baselineByteCount: 200
            ),
            ScanStore.Entry(
                path: "/b", title: "b", date: start + 10, byteCount: 70, itemCount: 1,
                inaccessibleCount: 0
            )
        ]
        // The scan of /a in memory lost an item since it was saved.
        let record = ScanRecord(
            url: URL(filePath: "/a", directoryHint: .isDirectory),
            title: "a",
            root: .testDirectory(path: "/a", children: [.testFile(path: "/a/file", bytes: 450)]),
            inaccessibleCount: 0,
            date: start
        )

        let scans = RecentScan.merging(records: [record], entries: entries)

        #expect(scans.map(\.path) == ["/b", "/a"])
        #expect(scans[0].growth == nil)
        #expect(scans[1].byteCount == 450)
        #expect(scans[1].growth == 250)
        #expect(scans[1].baselineDate == start - 90_000)
    }

    @Test
    func setsASizeAsItsNumberAndItsUnit() {
        let size = AppTheme.split(2_500_000_000)
        #expect(size.unit == "GB")
        #expect(size.number == 2.5.formatted(.number.precision(.fractionLength(1))))
        #expect(AppTheme.split(0) == ("0", "KB"))
    }

    @Test
    func theTrendLeavesAirAroundTheReadings() {
        let day = Date(timeIntervalSince1970: 1_700_000_000)
        let flat = [FreeSpaceSample(day: day, availableByteCount: 80_000_000_000)]
        #expect(DashboardTrendView.domain(of: flat) == 79...81)

        let falling = [
            FreeSpaceSample(day: day, availableByteCount: 80_000_000_000),
            FreeSpaceSample(day: day + 86_400, availableByteCount: 60_000_000_000)
        ]
        #expect(DashboardTrendView.domain(of: falling) == 56...84)
        // Never below an empty disk.
        #expect(DashboardTrendView.domain(of: [FreeSpaceSample(day: day, availableByteCount: 0)]).lowerBound == 0)
    }
}

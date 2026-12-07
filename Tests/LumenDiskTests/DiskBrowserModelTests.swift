import Foundation
import Testing
@testable import LumenDisk

@MainActor
struct DiskBrowserModelTests {
    @Test
    func ignoresASecondScanWhileOneIsRunning() {
        let model = DiskBrowserModel()
        let firstURL = FileManager.default.temporaryDirectory
            .appending(path: "first-scan", directoryHint: .isDirectory)
        let secondURL = FileManager.default.temporaryDirectory
            .appending(path: "second-scan", directoryHint: .isDirectory)

        model.startScan(at: firstURL)
        model.startScan(at: secondURL)

        #expect(model.isScanning)
        #expect(model.progress.currentPath == firstURL.path)
        model.stopScanning()
    }

    @Test
    func aStoppedScanCannotDisturbTheOneStartedAfterIt() async throws {
        let firstURL = try makeFolder(named: "first", fileCount: 300)
        let secondURL = try makeFolder(named: "second", fileCount: 3)
        defer {
            try? FileManager.default.removeItem(at: firstURL)
            try? FileManager.default.removeItem(at: secondURL)
        }
        let model = DiskBrowserModel()

        model.startScan(at: firstURL)
        model.stopScanning()
        model.startScan(at: secondURL)
        #expect(model.isScanning)
        try await waitUntil { !model.isScanning }

        // The first scan's cancellation, results, and progress all arrive late; none may
        // replace what the second scan produced.
        try await Task.sleep(for: .milliseconds(200))
        #expect(model.root?.path == secondURL.path)
        #expect(model.root?.indexedFileCount == 3)
        #expect(model.activeError == nil)
    }

    @Test
    func openingAFolderFromDeepInTheMapBuildsTheWholeTrail() async throws {
        let rootURL = try makeFolder(named: "root", fileCount: 1)
        defer { try? FileManager.default.removeItem(at: rootURL) }
        let deepURL = rootURL.appending(path: "a/b", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: deepURL, withIntermediateDirectories: true)
        try Data("x".utf8).write(to: deepURL.appending(path: "file.txt"))
        let model = DiskBrowserModel()

        model.startScan(at: rootURL)
        try await waitUntil { !model.isScanning }
        let deepNode = try #require(
            model.root?.child(named: "a")?.child(named: "b")
        )
        model.navigate(to: deepNode)

        #expect(model.navigationPath.map(\.name) == ["a", "b"])
        model.goBack()
        #expect(model.currentNode?.name == "a")
    }

    @Test
    func reopeningAScannedFolderShowsItAgainWhereItWasLeft() async throws {
        let firstURL = try makeFolder(named: "first", fileCount: 2)
        let secondURL = try makeFolder(named: "second", fileCount: 3)
        defer {
            try? FileManager.default.removeItem(at: firstURL)
            try? FileManager.default.removeItem(at: secondURL)
        }
        let innerURL = firstURL.appending(path: "inner", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: innerURL, withIntermediateDirectories: true)
        try Data("x".utf8).write(to: innerURL.appending(path: "file.txt"))
        let model = DiskBrowserModel()

        model.open(firstURL)
        try await waitUntil { !model.isScanning }
        let firstScanID = try #require(model.activeScanID)
        model.navigate(to: try #require(model.root?.child(named: "inner")))

        model.open(secondURL)
        try await waitUntil { !model.isScanning }
        #expect(model.root?.path == secondURL.path)
        #expect(model.records.map(\.url.path) == [secondURL.path, firstURL.path])

        // Nothing is scanned again: the result and the place in it come from memory.
        model.section = .cleanup
        model.open(firstURL)
        #expect(!model.isScanning)
        #expect(model.activeScanID == firstScanID)
        #expect(model.root?.path == firstURL.path)
        #expect(model.currentNode?.name == "inner")
        #expect(model.section == .browser)
        #expect(model.records.map(\.url.path) == [firstURL.path, secondURL.path])

        // A rescan replaces the kept result instead of adding another.
        model.rescan()
        try await waitUntil { !model.isScanning }
        #expect(model.activeScanID != firstScanID)
        #expect(model.records.count == 2)
    }

    @Test
    func opensAnyFolderOfTheScanInTheMapWhereverTheMapWas() async throws {
        let rootURL = try makeFolder(named: "root", fileCount: 1)
        defer { try? FileManager.default.removeItem(at: rootURL) }
        for name in ["a/b", "c"] {
            let url = rootURL.appending(path: name, directoryHint: .isDirectory)
            try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
            try Data("x".utf8).write(to: url.appending(path: "file.txt"))
        }
        let model = DiskBrowserModel()
        #expect(model.section == .dashboard)

        model.startScan(at: rootURL)
        try await waitUntil { !model.isScanning }
        model.showFolder(atPath: rootURL.appending(path: "a/b").path)
        #expect(model.navigationPath.map(\.name) == ["a", "b"])

        model.section = .dashboard
        model.showFolder(atPath: rootURL.appending(path: "c").path)
        #expect(model.navigationPath.map(\.name) == ["c"])
        #expect(model.section == .browser)
    }

    @Test
    func keepsOnlyTheMostRecentScans() async throws {
        let urls = try (0..<4).map { try makeFolder(named: "scan-\($0)", fileCount: 1) }
        defer { urls.forEach { try? FileManager.default.removeItem(at: $0) } }
        let model = DiskBrowserModel()

        for url in urls {
            model.open(url)
            try await waitUntil { !model.isScanning }
        }

        #expect(model.records.map(\.url.path) == urls.reversed().prefix(3).map(\.path))
        #expect(model.record(forPath: urls[0].path) == nil)
    }

    @Test
    func stoppingAScanReturnsToTheLastResult() async throws {
        let firstURL = try makeFolder(named: "first", fileCount: 2)
        let secondURL = try makeFolder(named: "second", fileCount: 300)
        defer {
            try? FileManager.default.removeItem(at: firstURL)
            try? FileManager.default.removeItem(at: secondURL)
        }
        let model = DiskBrowserModel()

        model.open(firstURL)
        try await waitUntil { !model.isScanning }
        model.open(secondURL)
        model.stopScanning()

        #expect(model.root?.path == firstURL.path)
        #expect(model.scannedURL?.path == firstURL.path)
    }

    private func makeFolder(named name: String, fileCount: Int) throws -> URL {
        let url = FileManager.default.temporaryDirectory
            .appending(path: "\(name)-\(UUID().uuidString)", directoryHint: .isDirectory)
            .resolvingSymlinksInPath()
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        for index in 0..<fileCount {
            try Data("x".utf8).write(to: url.appending(path: "file-\(index).txt"))
        }
        return url
    }

    private func waitUntil(_ condition: () -> Bool) async throws {
        for _ in 0..<500 where !condition() {
            try await Task.sleep(for: .milliseconds(10))
        }
        try #require(condition())
    }
}

@MainActor
struct SavedScanTests {
    @Test
    func aScanIsThereAgainAtTheNextLaunch() async throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        try folder.write("scanned/inner/file.txt", bytes: 4_000)
        let scannedURL = folder.url.appending(path: "scanned", directoryHint: .isDirectory)
        let store = ScanStore(directory: folder.url.appending(path: "store"))
        let settings = AppSettings()

        let first = DiskBrowserModel(settings: settings, store: store)
        first.open(scannedURL)
        try await waitUntil { !first.isScanning }
        try await waitUntil { first.savedEntry(forPath: scannedURL.path) != nil }
        #expect(settings.lastShownPath == scannedURL.path)

        // A new model stands for the app being opened again.
        let second = DiskBrowserModel(settings: settings, store: store)
        await second.restoreSavedScans()
        try await waitUntil { second.root != nil }

        #expect(!second.isScanning)
        // The app opens on the overview, with the scan loaded behind it.
        #expect(second.section == .dashboard)
        #expect(second.root?.path == scannedURL.path)
        #expect(second.root?.indexedFileCount == 1)
        #expect(second.activeRecord?.checkpoint != nil)

        second.forgetScan(atPath: scannedURL.path)
        #expect(second.root == nil)
        #expect(second.savedEntries.isEmpty)
        #expect(settings.lastShownPath == nil)
    }

    @Test
    func updatingReadsWhatChangedAndKeepsThePlace() async throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        try folder.write("scanned/inner/file.txt", bytes: 4_000)
        let scannedURL = folder.url.appending(path: "scanned", directoryHint: .isDirectory)
        let model = DiskBrowserModel(store: ScanStore(directory: folder.url.appending(path: "store")))

        model.open(scannedURL)
        try await waitUntil { !model.isScanning }
        let firstScanID = try #require(model.activeScanID)
        model.navigate(to: try #require(model.root?.child(named: "inner")))
        model.section = .cleanup

        try folder.write("scanned/inner/added.txt", bytes: 90_000)
        // macOS records changes a moment after they happen.
        for _ in 0..<40 where model.currentNode?.indexedFileCount != 2 {
            model.update()
            try await waitUntil { !model.isUpdating && !model.isScanning }
            try await Task.sleep(for: .milliseconds(250))
        }

        #expect(model.currentNode?.name == "inner")
        #expect(model.currentNode?.indexedFileCount == 2)
        #expect(model.activeScanID != firstScanID)
        #expect(model.records.count == 1)
        // Updating does not take the user away from the screen they are on.
        #expect(model.section == .cleanup)
        // What the update's screen says once it is over.
        #expect(model.updateProgress.isComplete)
        #expect(model.updateProgress.refreshedDirectoryCount >= 1)
        #expect(model.updateProgress.fraction == 1)
    }

    @Test
    func scanningAgainMeasuresAgainstTheSizeFromLastTime() async throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        try folder.write("scanned/file.bin", bytes: 200_000)
        let model = DiskBrowserModel()

        model.open(folder.url.appending(path: "scanned", directoryHint: .isDirectory))
        // Never scanned: there is nothing to measure the scan against.
        #expect(model.isScanning)
        #expect(model.scanFraction == nil)
        try await waitUntil { !model.isScanning }
        let size = try #require(model.root?.byteCount)

        model.rescan()
        #expect(model.isScanning)
        #expect(model.expectedScanByteCount == size)
        #expect(model.scanFraction == 0)
        try await waitUntil { !model.isScanning }
        #expect(model.root?.byteCount == size)
    }

    @Test
    func theKeyboardWalksTheListAndTheFolders() async throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        try folder.write("scanned/big/inner.bin", bytes: 300_000)
        try folder.write("scanned/medium.bin", bytes: 100_000)
        try folder.write("scanned/small.bin", bytes: 10_000)
        let model = DiskBrowserModel()

        model.open(folder.url.appending(path: "scanned", directoryHint: .isDirectory))
        try await waitUntil { !model.isScanning }
        #expect(model.selectedName == nil)

        // Down from nothing starts at the top; the ends hold.
        model.moveSelection(by: 1)
        #expect(model.selectedName == "big")
        model.moveSelection(by: -1)
        #expect(model.selectedName == "big")
        model.moveSelection(by: 5)
        #expect(model.selectedName == "small.bin")

        // A file does not open; a folder does, and leaving it selects it again.
        model.openSelection()
        #expect(model.navigationPath.isEmpty)
        model.moveSelection(by: -2)
        model.openSelection()
        #expect(model.currentNode?.name == "big")
        #expect(model.selectedName == nil)
        model.goBack()
        #expect(model.selectedName == "big")

        // Filtering the selected row away leaves nothing selected.
        model.searchText = "medium"
        #expect(model.selectedName == nil)
        model.moveSelection(by: -1)
        #expect(model.selectedName == "medium.bin")
    }

    @Test
    func aLiveUpdateChangesTheScanOnScreenInPlace() async throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        try folder.write("scanned/inner/file.txt", bytes: 4_000)
        let scannedURL = folder.url.appending(path: "scanned", directoryHint: .isDirectory)
        let model = DiskBrowserModel(store: ScanStore(directory: folder.url.appending(path: "store")))

        model.open(scannedURL)
        try await waitUntil { !model.isScanning }
        let scanID = try #require(model.activeScanID)
        let scanDate = try #require(model.activeRecord?.date)
        model.navigate(to: try #require(model.root?.child(named: "inner")))
        model.section = .duplicates

        try folder.write("scanned/inner/added.txt", bytes: 90_000)
        // macOS records changes a moment after they happen.
        for _ in 0..<40 where model.currentNode?.indexedFileCount != 2 {
            #expect(await model.updateLive())
            try await Task.sleep(for: .milliseconds(250))
        }

        #expect(model.currentNode?.name == "inner")
        #expect(model.currentNode?.indexedFileCount == 2)
        #expect(model.root?.indexedFileCount == 2)
        // The same scan: what the tools found for it still stands.
        #expect(model.activeScanID == scanID)
        #expect(model.records.count == 1)
        #expect(model.section == .duplicates)
        #expect(try #require(model.activeRecord?.date) > scanDate)
        #expect(!model.isUpdating && !model.isScanning)
    }

    @Test
    func comparesAgainstTheEarlierScanOfTheSameFolder() async throws {
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        try folder.write("scanned/grows.bin", bytes: 10_000)
        try folder.write("scanned/shrinks.bin", bytes: 400_000)
        try folder.write("scanned/same.bin", bytes: 50_000)
        let scannedURL = folder.url.appending(path: "scanned", directoryHint: .isDirectory)
        let model = DiskBrowserModel(store: ScanStore(directory: folder.url.appending(path: "store")))

        model.open(scannedURL)
        try await waitUntil { !model.isScanning }
        try await waitUntil { model.savedEntry(forPath: scannedURL.path) != nil }
        #expect(model.comparisonDate == nil)

        try folder.write("scanned/grows.bin", bytes: 900_000)
        try folder.write("scanned/shrinks.bin", bytes: 100_000)
        try folder.write("scanned/new.bin", bytes: 200_000)
        model.rescan()
        try await waitUntil { !model.isScanning }
        try await waitUntil { model.comparisonDate != nil }

        model.toggleComparison()
        try await waitUntil { model.comparison != nil }
        let children = Dictionary(uniqueKeysWithValues: model.displayedChildren.map { ($0.name, $0) })
        let grows = try #require(children["grows.bin"])
        let shrinks = try #require(children["shrinks.bin"])
        let new = try #require(children["new.bin"])
        let same = try #require(children["same.bin"])

        #expect(model.displayedChildren.map(\.name) == ["grows.bin", "new.bin", "same.bin", "shrinks.bin"])
        #expect(try #require(model.growth(of: grows)) > 800_000)
        #expect(try #require(model.growth(of: shrinks)) < -200_000)
        #expect(model.growth(of: same) == 0)
        #expect(model.isNewSinceComparison(new))
        #expect(!model.isNewSinceComparison(grows))
        #expect(try #require(model.currentFolderGrowth) > 500_000)

        model.toggleComparison()
        #expect(model.comparison == nil)
        #expect(model.growth(of: grows) == nil)
        #expect(model.displayedChildren.first?.name == "grows.bin")
    }

    @Test
    func theSpaceBarPreviewsWhatThePointerIsOnAndClosesThePreview() {
        let model = DiskBrowserModel()
        let url = URL(filePath: "/tmp/file.txt")

        model.toggleQuickLook()
        #expect(model.quickLookURL == nil)

        model.pointedURL = url
        model.toggleQuickLook()
        #expect(model.quickLookURL == url)
        model.toggleQuickLook()
        #expect(model.quickLookURL == nil)
    }

    private func waitUntil(_ condition: () -> Bool) async throws {
        for _ in 0..<500 where !condition() {
            try await Task.sleep(for: .milliseconds(10))
        }
        try #require(condition())
    }
}

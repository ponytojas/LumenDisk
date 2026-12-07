import AppKit
import Observation

@MainActor
@Observable
final class DiskBrowserModel {
    private(set) var root: FileNode?
    /// The scanned folder's name as Finder shows it, such as "Macintosh HD" for `/`.
    private(set) var rootTitle = ""
    private(set) var scannedURL: URL?
    /// Finished scans kept in memory, most recently shown first.
    private(set) var records: [ScanRecord] = []
    /// Scans kept on disk from this and earlier launches, most recent first.
    private(set) var savedEntries: [ScanStore.Entry] = []
    private(set) var activeScanID: UUID?
    private(set) var navigationPath: [FileNode] = []
    private(set) var displayedChildren: [FileNode] = []
    /// The item of the list the keyboard is on, by its name.
    private(set) var selectedName: String?
    private(set) var diskMapSegments: [SunburstSegment] = []
    /// The folder on screen split by kind of file, worked out in the background.
    private(set) var typeShares: [FileTypeShare] = []
    private(set) var progress = ScanProgress()
    private(set) var isScanning = false
    /// The size the folder being scanned had the last time, which the scan's bar
    /// measures against; `nil` when it has not been scanned before.
    private(set) var expectedScanByteCount: Int64?
    /// A saved scan is being read from disk.
    private(set) var isLoadingSavedScan = false
    /// The visible scan is being brought up to date because the user asked for it.
    private(set) var isUpdating = false
    /// How far that update has got, and how it ended once it is over.
    private(set) var updateProgress = ScanUpdateProgress()
    /// The earlier scan the folder on screen is being compared with.
    private(set) var comparison: ScanComparison?
    private(set) var isLoadingComparison = false
    var section = AppSection.dashboard
    var searchText = "" {
        didSet {
            if searchText != oldValue { refreshDisplayedContent() }
        }
    }
    var activeError: ErrorPresentation?
    /// The file Quick Look is showing.
    var quickLookURL: URL?
    /// The item under the pointer, which the space bar previews.
    var pointedURL: URL?
    let settings: AppSettings
    let statistics: UsageStatistics
    let dashboard = DashboardModel()
    let cleanup: CleanupModel
    let largeFiles = LargeFilesModel()
    let duplicates = DuplicatesModel()
    let uninstaller = UninstallerModel()
    private(set) var startupVolume = VolumeCapacity.startupDisk()

    @ObservationIgnored
    private let store: ScanStore?
    @ObservationIgnored
    private var scanTask: Task<Void, Never>?
    /// Identifies the current scan so results and progress from a stopped one are dropped.
    @ObservationIgnored
    private var scanGeneration = 0
    /// Where the filesystem's history stood when the running scan started.
    @ObservationIgnored
    private var pendingCheckpoint: ScanCheckpoint?
    /// The scanner's latest report. The screen is given one every `progressInterval`
    /// and not every one: they come by the thousand.
    @ObservationIgnored
    private var latestProgress = ScanProgress()
    @ObservationIgnored
    private var lastProgressDate = Date.distantPast
    @ObservationIgnored
    private var saveTask: Task<Void, Never>?
    /// The scans edited in memory since they were last written.
    @ObservationIgnored
    private var unsavedScanIDs: Set<UUID> = []
    /// Reports changes below the scan on screen, while live updates are on.
    @ObservationIgnored
    private var watcher: FileEventWatcher?
    @ObservationIgnored
    private var watchedScanID: UUID?
    @ObservationIgnored
    private var liveUpdateTask: Task<Void, Never>?
    @ObservationIgnored
    private var liveSaveTask: Task<Void, Never>?
    /// Something changed on disk that the scan on screen does not show yet.
    @ObservationIgnored
    private var hasUnreadChanges = false
    @ObservationIgnored
    private var lastLiveUpdate = Date.distantPast
    /// Advances whenever the tree on screen is edited in place, so work started on an
    /// older version of it can tell.
    @ObservationIgnored
    private var treeRevision = 0
    @ObservationIgnored
    private var breakdownTask: Task<Void, Never>?
    @ObservationIgnored
    private var breakdownKey = ""
    /// Sizes in the earlier scan of what the folder on screen holds, by name.
    @ObservationIgnored
    private var baselineSizes: [String: Int64] = [:]
    @ObservationIgnored
    private var baselineFolderByteCount: Int64?

    init(
        settings: AppSettings = AppSettings(),
        statistics: UsageStatistics = UsageStatistics(),
        store: ScanStore? = nil
    ) {
        self.settings = settings
        self.statistics = statistics
        self.store = store
        cleanup = CleanupModel(settings: settings)
    }

    var currentNode: FileNode? {
        navigationPath.last ?? root
    }

    var breadcrumbs: [FileNode] {
        guard let root else { return [] }
        return [root] + navigationPath
    }

    var canStartScan: Bool {
        !isScanning && !isLoadingSavedScan && !isUpdating
    }

    var activeRecord: ScanRecord? {
        records.first { $0.id == activeScanID }
    }

    func record(forPath path: String) -> ScanRecord? {
        records.first { $0.url.path == path }
    }

    func savedEntry(forPath path: String) -> ScanStore.Entry? {
        savedEntries.first { $0.path == path }
    }

    func title(for node: FileNode) -> String {
        guard let root, node.name == root.name, node.parentPath == root.parentPath else {
            return node.name
        }
        return rootTitle
    }

    func presentFolderPicker() {
        guard canStartScan else { return }
        let panel = NSOpenPanel()
        panel.title = String(localized: "Choose a folder to scan")
        panel.prompt = String(localized: "Scan")
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.canCreateDirectories = false

        panel.begin { [weak self] response in
            guard response == .OK, let url = panel.url else { return }
            Task { @MainActor [weak self] in
                self?.open(url)
            }
        }
    }

    // MARK: - Scans

    /// Lists the scans kept on disk and shows the one that was on screen last time.
    /// Called once, at launch.
    func restoreSavedScans() async {
        guard let store else { return }
        savedEntries = await store.entries()
        if root == nil, canStartScan, let path = settings.lastShownPath, savedEntry(forPath: path) != nil {
            // The app opens on the overview; the scan loads behind it.
            loadSavedScan(at: URL(filePath: path, directoryHint: .isDirectory), staysInSection: true)
        }
    }

    /// How often the numbers of a scan in progress change on screen: slowly enough
    /// for a digit to finish rolling before it changes again.
    static let progressInterval: TimeInterval = 0.2

    /// The part of the scan in progress that is done, from 0 to 1, judged by the size
    /// the folder had the last time; `nil` when that is not known.
    var scanFraction: Double? {
        guard let expectedScanByteCount, expectedScanByteCount > 0 else { return nil }
        return min(1, Double(progress.discoveredBytes) / Double(expectedScanByteCount))
    }

    /// Shows the scan of `url`, reusing the one in memory or on disk when there is one.
    /// Use `update()` or `rescan()` to look at the disk again.
    func open(_ url: URL) {
        guard canStartScan else { return }
        if let record = record(forPath: url.path) {
            show(record)
        } else if savedEntry(forPath: url.path) != nil, store != nil {
            loadSavedScan(at: url)
        } else {
            startScan(at: url)
        }
    }

    func startScan(at url: URL) {
        guard canStartScan else { return }
        stashActiveScan()
        scanGeneration += 1
        let generation = scanGeneration

        // The startup disk has a size before it is ever scanned: what it has in use.
        expectedScanByteCount = record(forPath: url.path)?.root.byteCount
            ?? savedEntry(forPath: url.path)?.byteCount
            ?? (url.path == "/" ? startupVolume?.usedByteCount : nil)
        resetVisibleScan(for: url)
        progress = ScanProgress(currentPath: url.path)
        latestProgress = progress
        lastProgressDate = .distantPast
        isScanning = true
        // Taken before the first folder is read, so nothing that changes during the
        // scan is missed by a later update.
        pendingCheckpoint = ScanCheckpoint.current(forPath: url.path)

        scanTask = Task { [weak self] in
            let result: Result<FileNode, Error>
            do {
                let scannedRoot = try await DiskScanner().scan(url: url) { [weak self] scanProgress in
                    Task { @MainActor in
                        self?.receive(scanProgress, generation: generation)
                    }
                }
                result = .success(scannedRoot)
            } catch {
                result = .failure(error)
            }
            self?.finishScan(result, generation: generation)
        }
    }

    /// Walks the whole folder again.
    func rescan() {
        guard let scannedURL else { return }
        startScan(at: scannedURL)
    }

    /// Brings the visible scan up to date by reading only the folders macOS says have
    /// changed. Falls back to a full scan when that history is not available.
    func update() {
        guard canStartScan, let record = activeRecord, let root else { return }
        guard let checkpoint = record.checkpoint else {
            startScan(at: record.url)
            return
        }
        stashActiveScan()
        scanGeneration += 1
        let generation = scanGeneration
        let nextCheckpoint = ScanCheckpoint.current(forPath: record.url.path)
        updateProgress = ScanUpdateProgress(currentPath: record.url.path)
        lastProgressDate = .distantPast
        isUpdating = true

        scanTask = Task { [weak self] in
            do {
                let result = try await ScanUpdater().update(root, since: checkpoint) { [weak self] progress in
                    Task { @MainActor in
                        self?.receive(progress, generation: generation)
                    }
                }
                self?.finishUpdate(result, of: record.id, checkpoint: nextCheckpoint, generation: generation)
            } catch {
                // Stopped by the user: the scan on screen is still the one from before.
            }
        }
    }

    // MARK: - Live updates

    /// The least time between two live updates: a busy folder changes all the time.
    static let liveUpdateInterval: TimeInterval = 10

    /// Starts or stops watching the scan on screen, as the setting and the screen say.
    func watchActiveScan() {
        let record = settings.updatesAutomatically ? activeRecord : nil
        guard record?.id != watchedScanID else { return }
        watcher = nil
        watchedScanID = record?.id
        liveUpdateTask?.cancel()
        liveUpdateTask = nil
        hasUnreadChanges = false

        guard let record, record.checkpoint != nil else { return }
        watcher = FileEventWatcher(path: record.url.path) { [weak self] in
            Task { @MainActor in
                self?.hasUnreadChanges = true
                self?.scheduleLiveUpdate()
            }
        }
    }

    /// Runs a live update once the interval since the last one has passed. Nothing
    /// is read while the app is in the background; `appDidBecomeActive` catches up.
    func scheduleLiveUpdate() {
        guard hasUnreadChanges, liveUpdateTask == nil, NSApplication.shared.isActive else { return }
        let wait = max(0, Self.liveUpdateInterval - Date.now.timeIntervalSince(lastLiveUpdate))
        liveUpdateTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(wait))
            guard !Task.isCancelled, let self else { return }
            let didRun = await self.updateLive()
            guard !Task.isCancelled else { return }
            self.liveUpdateTask = nil
            // A scan in progress owns the screen; its result starts a new watch.
            if didRun {
                self.scheduleLiveUpdate()
            }
        }
    }

    func appDidBecomeActive() {
        scheduleLiveUpdate()
    }

    /// Brings the scan on screen up to date in place: the same scan, in the same
    /// folder, with what the tools found for it left alone. Unlike `update`, it never
    /// falls back to a full scan. Returns whether it ran.
    @discardableResult
    func updateLive() async -> Bool {
        guard canStartScan, let record = activeRecord, let root, let checkpoint = record.checkpoint
        else { return false }
        hasUnreadChanges = false
        let generation = scanGeneration
        let revision = treeRevision
        let nextCheckpoint = ScanCheckpoint.current(forPath: record.url.path)

        let result = try? await ScanUpdater().update(root, since: checkpoint)
        lastLiveUpdate = .now
        guard generation == scanGeneration, activeScanID == record.id, canStartScan else { return true }
        guard revision == treeRevision else {
            // The tree was edited while its changes were read; read them again.
            hasUnreadChanges = true
            return true
        }
        guard let result else {
            // The history is gone or too much changed. That needs a full scan, which
            // is the user's to ask for.
            watcher = nil
            return true
        }
        guard let index = records.firstIndex(where: { $0.id == record.id }) else { return true }

        records[index].checkpoint = nextCheckpoint
        guard result.refreshedDirectoryCount > 0 else { return true }
        stashActiveScan()
        records[index].root = result.root
        records[index].date = .now
        self.root = result.root
        navigationPath = trail(named: records[index].navigationNames, in: result.root)
        refreshDisplayedContent()
        refreshVolumeCapacity()
        saveAfterLiveUpdates()
        return true
    }

    /// Live updates can come every few seconds, and writing a large scan takes longer
    /// than that; one write covers all those of the next two minutes.
    private func saveAfterLiveUpdates() {
        guard store != nil, liveSaveTask == nil else { return }
        liveSaveTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(120))
            guard let self else { return }
            self.liveSaveTask = nil
            self.stashActiveScan()
            if let record = self.activeRecord {
                self.save(record)
            }
        }
    }

    func showStartupDisk() {
        open(URL(filePath: "/", directoryHint: .isDirectory))
    }

    func showHome() {
        open(FileManager.default.homeDirectoryForCurrentUser)
    }

    func showDownloads() {
        open(.downloadsDirectory)
    }

    func showApplications() {
        open(URL(filePath: "/Applications", directoryHint: .isDirectory))
    }

    func stopScanning() {
        guard isScanning || isUpdating else { return }
        scanTask?.cancel()
        scanTask = nil
        scanGeneration += 1
        if isUpdating {
            isUpdating = false
            updateProgress = ScanUpdateProgress()
            return
        }
        scannedURL = nil
        isScanning = false
        showMostRecentRecord()
    }

    /// Forgets a scan, in memory and on disk.
    func forgetScan(atPath path: String) {
        guard canStartScan else { return }
        let wasActive = activeRecord?.url.path == path
        discard(records.filter { $0.url.path == path })
        records.removeAll { $0.url.path == path }
        savedEntries.removeAll { $0.path == path }
        if settings.lastShownPath == path {
            settings.lastShownPath = nil
        }
        if let store {
            Task { await store.remove(path: path) }
        }
        guard wasActive else { return }
        root = nil
        activeScanID = nil
        scannedURL = nil
        navigationPath = []
        comparison = nil
        refreshDisplayedContent()
        watchActiveScan()
        showMostRecentRecord()
    }

    func openFullDiskAccessSettings() {
        guard let settingsURL = URL(
            string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles"
        ) else { return }
        NSWorkspace.shared.open(settingsURL)
    }

    func refreshVolumeCapacity() {
        startupVolume = VolumeCapacity.startupDisk()
        if let startupVolume {
            statistics.recordFreeSpace(startupVolume.availableByteCount)
        }
    }

    func openBin() {
        NSWorkspace.shared.open(.trashDirectory)
    }

    func openInFinder(_ node: FileNode) {
        NSWorkspace.shared.activateFileViewerSelecting([node.url])
    }

    func openInFinder(_ url: URL) {
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }

    func moveToBin(_ node: FileNode) {
        guard canStartScan else { return }
        let name = node.name
        let item = (path: node.path, byteCount: node.byteCount)

        Task { [weak self] in
            guard let self else { return }
            if await !self.moveToBin([item]).isEmpty {
                self.activeError = ErrorPresentation(
                    title: String(localized: "Couldn’t move “\(name)” to the Bin"),
                    message: String(localized: "It may be in use or protected by macOS.")
                )
            }
        }
    }

    /// Moves items to the Bin and drops them from every scan. Returns the paths that
    /// could not be moved.
    func moveToBin(_ items: [(path: String, byteCount: Int64)]) async -> [String] {
        var moved: [(path: String, byteCount: Int64)] = []
        var failedPaths: [String] = []
        for item in items {
            do {
                try await FileRecycler.moveToBin(URL(filePath: item.path))
                moved.append(item)
            } catch {
                failedPaths.append(item.path)
            }
        }
        removeFromScanResults(moved)
        statistics.recordRemoval(itemCount: moved.count, byteCount: moved.reduce(0) { $0 + $1.byteCount })
        refreshVolumeCapacity()
        return failedPaths
    }

    // MARK: - Quick Look

    func quickLook(_ url: URL) {
        quickLookURL = url
    }

    /// What the space bar does: preview the item under the pointer, or close the preview.
    func toggleQuickLook() {
        quickLookURL = quickLookURL == nil ? pointedURL : nil
    }

    // MARK: - Navigation

    // MARK: - Keyboard selection

    var selectedNode: FileNode? {
        selectedName.flatMap { name in displayedChildren.first { $0.name == name } }
    }

    /// Moves the selection down the list by `offset` rows, or up when it is negative.
    /// With nothing selected, it starts at the end it is moving away from.
    func moveSelection(by offset: Int) {
        guard !displayedChildren.isEmpty, offset != 0 else { return }
        let last = displayedChildren.count - 1
        let index = displayedChildren.firstIndex { $0.name == selectedName }
            .map { min(last, max(0, $0 + offset)) }
            ?? (offset > 0 ? 0 : last)
        selectedName = displayedChildren[index].name
    }

    func openSelection() {
        if let selectedNode {
            navigate(to: selectedNode)
        }
    }

    func moveSelectionToBin() {
        guard let node = selectedNode else { return }
        // The row that takes its place is the next one to act on.
        let index = displayedChildren.firstIndex { $0.name == node.name } ?? 0
        let next = displayedChildren.dropFirst(index + 1).first ?? displayedChildren.prefix(index).last
        moveToBin(node)
        selectedName = next?.name
    }

    func navigate(to node: FileNode) {
        guard node.canNavigate else { return }

        // The disk map also offers folders two and three levels down, so rebuild the
        // whole trail instead of assuming a direct child.
        var trail: [FileNode] = []
        if let currentNode, findTrail(to: node.path, from: currentNode, into: &trail) {
            navigationPath.append(contentsOf: trail)
        } else {
            navigationPath.append(node)
        }
        searchText = ""
        refreshDisplayedContent()
    }

    /// Opens the folder that holds `path` in the disk map.
    func reveal(path: String) {
        showFolder(atPath: FileNode.splitPath(path).parentPath)
    }

    /// Opens a folder of the scan in the disk map, wherever the map was.
    func showFolder(atPath path: String) {
        guard let root, let folder = root.node(atPath: path) else { return }
        var trail: [FileNode] = []
        _ = findTrail(to: folder.path, from: root, into: &trail)
        navigationPath = trail
        searchText = ""
        section = .browser
        refreshDisplayedContent()
    }

    func navigateToBreadcrumb(at index: Int) {
        guard index >= 0, index <= navigationPath.count else { return }
        navigationPath = Array(navigationPath.prefix(index))
        searchText = ""
        refreshDisplayedContent()
    }

    func goBack() {
        guard let left = navigationPath.popLast() else { return }
        searchText = ""
        // Back in the enclosing folder, the one just left is where the keyboard was.
        selectedName = left.name
        refreshDisplayedContent()
    }

    // MARK: - Comparison

    /// When the earlier scan of the visible folder was taken, if one is kept.
    var comparisonDate: Date? {
        store == nil ? nil : activeRecord?.baselineDate
    }

    /// Shows or hides how each item changed since the earlier scan.
    func toggleComparison() {
        if let comparison {
            discard(comparison)
            self.comparison = nil
            refreshDisplayedContent()
            return
        }
        guard let store, let record = activeRecord, let date = record.baselineDate,
              !isLoadingComparison
        else { return }
        isLoadingComparison = true

        Task { [weak self] in
            let baseline = try? await store.loadBaseline(path: record.url.path)
            self?.finishLoadingComparison(baseline, date: date, scanID: record.id)
        }
    }

    /// How much `node`, an item of the folder on screen, grew since the earlier scan.
    /// Negative when it shrank; `nil` when nothing is being compared.
    func growth(of node: FileNode) -> Int64? {
        comparison == nil ? nil : node.byteCount - (baselineSizes[node.name] ?? 0)
    }

    func isNewSinceComparison(_ node: FileNode) -> Bool {
        comparison != nil && baselineSizes[node.name] == nil
    }

    /// How much the folder on screen grew since the earlier scan.
    var currentFolderGrowth: Int64? {
        guard comparison != nil, let currentNode else { return nil }
        return currentNode.byteCount - (baselineFolderByteCount ?? 0)
    }

    // MARK: - Cleanup

    func showCleanup() async {
        await cleanup.show(scanID: activeScanID, root: root, liveScanIDs: Set(records.map(\.id)))
    }

    func refreshCleanup() async {
        await cleanup.refresh(
            scanID: activeScanID,
            root: root,
            liveScanIDs: Set(records.map(\.id))
        )
    }

    func removeCleanupSelection() async {
        let removed = await cleanup.removeSelection()
        // Only folders have a place in the index; a branch or a snapshot does not.
        removeFromScanResults(
            removed.filter { $0.removal == .moveToBin }.map { ($0.path, $0.byteCount) }
        )
        // Emptying the Bin is left out: what is in it was counted when it was moved there.
        let counted = removed.filter { $0.removal != .emptyBin }
        statistics.recordRemoval(itemCount: counted.count, byteCount: counted.reduce(0) { $0 + $1.byteCount })
        refreshVolumeCapacity()
    }

    // MARK: - Other tools

    func moveSelectedDuplicatesToBin() async {
        let selectedCount = duplicates.selectedFiles.count
        // Reading the files again would take as long as the search did; their length
        // and date say whether anything touched them since.
        let files = duplicates.verifiedSelection()
        let failed = Set(await moveToBin(files.map { ($0.path, $0.byteCount) }))
        duplicates.didRemove(paths: Set(files.map(\.path)).subtracting(failed))
        if files.count < selectedCount {
            activeError = ErrorPresentation(
                title: String(localized: "Some files changed since they were compared"),
                message: String(localized: "\(selectedCount - files.count) of \(selectedCount) copies were left where they are, because a file of their group is no longer the one Lumen read. Look for duplicates again to compare them as they are now.")
            )
        } else if !failed.isEmpty {
            activeError = ErrorPresentation(
                title: String(localized: "Some copies could not be moved"),
                message: String(localized: "\(failed.count) of \(files.count) are still in place. They may be in use or protected by macOS.")
            )
        }
    }

    func moveLargeFileToBin(_ file: LargeFile) async {
        if await moveToBin([(file.path, file.byteCount)]).isEmpty {
            largeFiles.didRemove(path: file.path)
        } else {
            activeError = ErrorPresentation(
                title: String(localized: "Couldn’t move “\(file.name)” to the Bin"),
                message: String(localized: "It may be in use or protected by macOS.")
            )
        }
    }

    func uninstall(_ app: InstalledApp) async {
        let outcome = await uninstaller.uninstall(app)
        removeFromScanResults(outcome.removed)
        statistics.recordRemoval(
            itemCount: outcome.removed.count,
            byteCount: outcome.removed.reduce(0) { $0 + $1.byteCount }
        )
        refreshVolumeCapacity()
        if !outcome.failedNames.isEmpty {
            activeError = ErrorPresentation(
                title: String(localized: "Couldn’t remove everything"),
                message: String(localized: "Still in place: \(outcome.failedNames.joined(separator: ", ")). They may be in use or protected by macOS.")
            )
        }
    }

    // MARK: - Private

    private func receive(_ scanProgress: ScanProgress, generation: Int) {
        guard generation == scanGeneration, isScanning else { return }
        latestProgress = scanProgress
        guard Date.now.timeIntervalSince(lastProgressDate) >= Self.progressInterval else { return }
        lastProgressDate = .now
        progress = scanProgress
    }

    private func receive(_ progress: ScanUpdateProgress, generation: Int) {
        guard generation == scanGeneration, isUpdating,
              Date.now.timeIntervalSince(lastProgressDate) >= Self.progressInterval
        else { return }
        lastProgressDate = .now
        updateProgress = progress
    }

    /// Clears the screen for the scan of `url` that is about to be shown.
    private func resetVisibleScan(for url: URL) {
        root = nil
        activeScanID = nil
        scannedURL = url
        rootTitle = FileManager.default.displayName(atPath: url.path)
        navigationPath = []
        comparison = nil
        searchText = ""
        activeError = nil
        section = .browser
        refreshDisplayedContent()
        watchActiveScan()
    }

    private func finishScan(_ result: Result<FileNode, Error>, generation: Int) {
        guard generation == scanGeneration else { return }
        scanTask = nil
        isScanning = false
        // The reports held back since the last one shown.
        progress = latestProgress

        switch result {
        case let .success(scannedRoot):
            refreshVolumeCapacity()
            var record = ScanRecord(
                url: scannedURL ?? scannedRoot.url,
                title: rootTitle,
                root: scannedRoot,
                inaccessibleCount: progress.inaccessibleCount,
                date: .now
            )
            record.checkpoint = pendingCheckpoint
            record.baselineDate = savedEntry(forPath: record.url.path)?.baselineDate
            discard(records.filter { $0.url.path == record.url.path })
            records.removeAll { $0.url.path == record.url.path }
            show(record)
            save(record)
        case let .failure(error) where error is CancellationError:
            scannedURL = nil
            showMostRecentRecord()
        case let .failure(error):
            scannedURL = nil
            showMostRecentRecord()
            activeError = ErrorPresentation(
                title: String(localized: "Scan failed"),
                message: error.localizedDescription
            )
        }
    }

    private func finishUpdate(
        _ result: ScanUpdater.Result?,
        of scanID: UUID,
        checkpoint: ScanCheckpoint?,
        generation: Int
    ) {
        guard generation == scanGeneration else { return }
        scanTask = nil
        isUpdating = false
        guard let previous = records.first(where: { $0.id == scanID }) else { return }
        guard let result else {
            // The history is gone or too much changed.
            updateProgress = ScanUpdateProgress()
            startScan(at: previous.url)
            return
        }
        updateProgress.refreshedDirectoryCount = result.refreshedDirectoryCount
        updateProgress.isComplete = true

        var record = ScanRecord(
            url: previous.url,
            title: previous.title,
            root: result.root,
            inaccessibleCount: previous.inaccessibleCount,
            date: .now
        )
        record.navigationNames = previous.navigationNames
        record.checkpoint = checkpoint
        record.baselineDate = previous.baselineDate
        records.removeAll { $0.id == scanID }
        // An update can finish while another screen is open; it stays open.
        let visibleSection = section
        show(record)
        section = visibleSection
        refreshVolumeCapacity()
        save(record)
    }

    /// With `staysInSection`, the scan loads without taking over the screen.
    private func loadSavedScan(at url: URL, staysInSection: Bool = false) {
        guard let store else { return }
        stashActiveScan()
        scanGeneration += 1
        let generation = scanGeneration
        let visibleSection = section
        resetVisibleScan(for: url)
        if staysInSection {
            section = visibleSection
        }
        rootTitle = savedEntry(forPath: url.path)?.title ?? rootTitle
        isLoadingSavedScan = true

        scanTask = Task { [weak self] in
            let record = try? await store.load(path: url.path)
            self?.finishLoadingSavedScan(
                record,
                url: url,
                staysInSection: staysInSection,
                generation: generation
            )
        }
    }

    private func finishLoadingSavedScan(
        _ record: ScanRecord?,
        url: URL,
        staysInSection: Bool,
        generation: Int
    ) {
        guard generation == scanGeneration else { return }
        scanTask = nil
        isLoadingSavedScan = false
        if let record {
            // Whatever screen the user moved to meanwhile stays open.
            let visibleSection = section
            show(record)
            if staysInSection {
                section = visibleSection
            }
        } else {
            // Unreadable, perhaps written by another version: scan instead.
            forgetScan(atPath: url.path)
            startScan(at: url)
        }
    }

    /// Puts `record` on screen, adding it to the scans in memory when it is new.
    private func show(_ record: ScanRecord) {
        if record.id != activeScanID {
            stashActiveScan()
            records.removeAll { $0.id == record.id }
            records.insert(record, at: 0)
            trimRecords()

            root = record.root
            rootTitle = record.title
            scannedURL = record.url
            activeScanID = record.id
            navigationPath = trail(named: record.navigationNames, in: record.root)
            comparison = nil
            progress = ScanProgress(
                currentPath: record.root.path,
                discoveredBytes: record.root.byteCount,
                inaccessibleCount: record.inaccessibleCount
            )
            searchText = ""
            settings.lastShownPath = record.url.path
            refreshDisplayedContent()
            watchActiveScan()
        }
        section = .browser
    }

    /// After a scan that produced nothing, go back to what was on screen before it.
    private func showMostRecentRecord() {
        if let record = records.first {
            show(record)
        }
    }

    /// Saves where the user is in the visible scan before another one replaces it.
    private func stashActiveScan() {
        guard let root, let index = records.firstIndex(where: { $0.id == activeScanID })
        else { return }
        records[index].root = root
        records[index].navigationNames = navigationPath.map(\.name)
    }

    /// Keeps memory bounded: an index costs a few hundred megabytes per million items.
    private func trimRecords() {
        while records.count > 3
            || (records.count > 1 && records.reduce(0) { $0 + $1.itemCount } > 8_000_000) {
            discard(records.removeLast())
        }
    }

    private func save(_ record: ScanRecord) {
        guard let store else { return }
        Task { [weak self] in
            guard let entry = try? await store.save(record) else { return }
            let entries = await store.entries()
            self?.didSave(entry, entries: entries, scanID: record.id)
        }
    }

    private func didSave(_ entry: ScanStore.Entry, entries: [ScanStore.Entry], scanID: UUID) {
        savedEntries = entries
        if let index = records.firstIndex(where: { $0.id == scanID }) {
            records[index].baselineDate = entry.baselineDate
        }
    }

    /// Saves the scans in memory again, a moment after the last change to them, so a
    /// burst of removals costs one write.
    private func saveSoon() {
        guard store != nil else { return }
        saveTask?.cancel()
        saveTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled, let self else { return }
            self.stashActiveScan()
            for record in self.records where self.unsavedScanIDs.contains(record.id) {
                self.save(record)
            }
            self.unsavedScanIDs = []
        }
    }

    /// Lets go of an index away from the main actor. Freeing one of a few million
    /// items takes a tenth of a second, and the moment it is no longer wanted is the
    /// moment its replacement appears.
    private func discard<Value: Sendable>(_ value: consuming Value) {
        Task.detached(priority: .utility) { [value] in
            _ = value
        }
    }

    private func finishLoadingComparison(_ baseline: FileNode?, date: Date, scanID: UUID) {
        isLoadingComparison = false
        guard scanID == activeScanID else { return }
        guard let baseline else {
            activeError = ErrorPresentation(
                title: String(localized: "The earlier scan could not be read"),
                message: String(localized: "Scan again to start a new comparison.")
            )
            return
        }
        comparison = ScanComparison(baseline: baseline, date: date)
        refreshDisplayedContent()
    }

    private func trail(named names: [String], in root: FileNode) -> [FileNode] {
        var trail: [FileNode] = []
        var parent = root
        for name in names {
            guard let node = parent.child(named: name), node.canNavigate else { break }
            trail.append(node)
            parent = node
        }
        return trail
    }

    private func refreshDisplayedContent() {
        guard let currentNode else {
            displayedChildren = []
            selectedName = nil
            diskMapSegments = []
            typeShares = []
            breakdownKey = ""
            return
        }

        var children = currentNode.children
        if !searchText.isEmpty {
            children = children.filter { $0.name.localizedStandardContains(searchText) }
        }

        if let comparison {
            let earlier = comparison.baseline.node(atPath: currentNode.path)
            baselineFolderByteCount = earlier?.byteCount
            baselineSizes = Dictionary(
                (earlier?.children ?? []).map { ($0.name, $0.byteCount) }
            ) { first, _ in first }
            // What grew most comes first: that is the question being asked.
            children.sort { lhs, rhs in
                let lhsGrowth = lhs.byteCount - (baselineSizes[lhs.name] ?? 0)
                let rhsGrowth = rhs.byteCount - (baselineSizes[rhs.name] ?? 0)
                return lhsGrowth == rhsGrowth ? lhs.byteCount > rhs.byteCount : lhsGrowth > rhsGrowth
            }
        } else {
            baselineSizes = [:]
            baselineFolderByteCount = nil
        }

        displayedChildren = children
        if let selectedName, !children.contains(where: { $0.name == selectedName }) {
            self.selectedName = nil
        }
        diskMapSegments = SunburstMapAlgorithm.segments(
            root: currentNode,
            rootChildren: searchText.isEmpty ? currentNode.children : displayedChildren
        )
        refreshTypeShares(of: currentNode)
    }

    private func refreshTypeShares(of node: FileNode) {
        let key = "\(activeScanID?.uuidString ?? "")|\(node.path)|\(node.byteCount)"
        guard key != breakdownKey else { return }
        breakdownKey = key
        breakdownTask?.cancel()
        breakdownTask = Task { [weak self] in
            let shares = await Task.detached(priority: .userInitiated) {
                FileTypeBreakdown.shares(of: node)
            }.value
            guard !Task.isCancelled else { return }
            self?.typeShares = shares
        }
    }

    private func findTrail(
        to targetPath: String,
        from node: FileNode,
        into trail: inout [FileNode]
    ) -> Bool {
        let prefix = node.path == "/" ? "/" : node.path + "/"
        guard targetPath.hasPrefix(prefix) else { return false }

        var parent = node
        for name in targetPath.dropFirst(prefix.count).split(separator: "/") {
            guard let child = parent.child(named: name), child.canNavigate else { return false }
            trail.append(child)
            parent = child
        }
        return !trail.isEmpty
    }

    /// Drops items that no longer exist from every scan in memory, wherever they are.
    private func removeFromScanResults(_ removals: [(path: String, byteCount: Int64)]) {
        guard !removals.isEmpty else { return }
        treeRevision += 1
        stashActiveScan()
        for index in records.indices {
            for removal in removals {
                if let next = records[index].root.removing(
                    path: removal.path,
                    unindexedByteCount: removal.byteCount
                ) {
                    records[index].root = next
                    unsavedScanIDs.insert(records[index].id)
                }
            }
        }
        saveSoon()

        guard let activeRecord else { return }
        root = activeRecord.root
        // The trail holds copies of the old tree; follow the same names in the new one.
        navigationPath = trail(named: activeRecord.navigationNames, in: activeRecord.root)
        refreshDisplayedContent()
    }
}

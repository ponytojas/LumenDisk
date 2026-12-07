import AppKit
import Observation

@MainActor
@Observable
final class CleanupModel {
    enum SelectionState {
        case none
        case some
        case all
    }

    private(set) var candidatesByCategory: [CleanupCategory: [CleanupCandidate]] = [:]
    private(set) var selection: Set<String> = []
    private(set) var hasResults = false
    private(set) var isCleaning = false
    private(set) var outcome: CleanupOutcome?
    var collapsedCategories: Set<CleanupCategory> = []

    @ObservationIgnored
    private let settings: AppSettings

    /// Analyses under way. Results are kept, so each runs once until a refresh.
    private var pendingAnalysisCount = 0

    /// Caches and logs do not depend on what was scanned, so they are measured once.
    @ObservationIgnored
    private var knownCandidates: [CleanupCandidate]?
    /// Build artifacts and worktrees, kept per scan so switching between scans or
    /// screens never repeats the work.
    @ObservationIgnored
    private var candidatesByScan: [UUID: [CleanupCandidate]] = [:]
    @ObservationIgnored
    private var visibleScanID: UUID?
    @ObservationIgnored
    private var analysesInFlight: Set<UUID?> = []
    @ObservationIgnored
    private var isMeasuringKnownLocations = false
    /// Bumped by a refresh so results of analyses started before it are dropped.
    @ObservationIgnored
    private var generation = 0

    init(settings: AppSettings = AppSettings()) {
        self.settings = settings
    }

    var isAnalyzing: Bool {
        pendingAnalysisCount > 0
    }

    /// Whether anything selected would be deleted for good instead of going to the Bin.
    var selectionIsPermanent: Bool {
        selectedCandidates.contains(where: isRemovedPermanently)
    }

    func isRemovedPermanently(_ candidate: CleanupCandidate) -> Bool {
        candidate.removal != .moveToBin
            || (settings.deletesCachesDirectly && candidate.category.isRegenerable)
    }

    /// Stops suggesting `candidate` for good. It can be allowed again in Settings.
    func neverSuggest(_ candidate: CleanupCandidate) {
        settings.exclude(candidate.path)
        exclusionsChanged()
    }

    func exclusionsChanged() {
        rebuild()
        selection.formIntersection(candidatesByCategory.values.joined().map(\.id))
    }

    var visibleCategories: [CleanupCategory] {
        CleanupCategory.allCases.filter { candidatesByCategory[$0]?.isEmpty == false }
    }

    var totalByteCount: Int64 {
        candidatesByCategory.values.joined().reduce(0) { $0 + $1.byteCount }
    }

    /// The selected items, without those that sit inside another selected item and
    /// would otherwise be counted, and moved, twice.
    var selectedCandidates: [CleanupCandidate] {
        let selected = candidatesByCategory.values.joined()
            .filter { selection.contains($0.id) }
            .sorted { $0.path < $1.path }

        var result: [CleanupCandidate] = []
        for candidate in selected {
            if let last = result.last, last.contains(candidate) { continue }
            result.append(candidate)
        }
        return result
    }

    var selectedByteCount: Int64 {
        selectedCandidates.reduce(0) { $0 + $1.byteCount }
    }

    func candidates(in category: CleanupCategory) -> [CleanupCandidate] {
        candidatesByCategory[category] ?? []
    }

    func byteCount(of category: CleanupCategory) -> Int64 {
        candidates(in: category).reduce(0) { $0 + $1.byteCount }
    }

    func isSelected(_ candidate: CleanupCandidate) -> Bool {
        selection.contains(candidate.id)
    }

    func setSelected(_ isSelected: Bool, for candidate: CleanupCandidate) {
        if isSelected {
            selection.insert(candidate.id)
        } else {
            selection.remove(candidate.id)
        }
    }

    func selectionState(of category: CleanupCategory) -> SelectionState {
        let candidates = candidates(in: category)
        let selectedCount = candidates.count { selection.contains($0.id) }
        if selectedCount == 0 { return .none }
        return selectedCount == candidates.count ? .all : .some
    }

    func setSelected(_ isSelected: Bool, for category: CleanupCategory) {
        let identifiers = candidates(in: category).map(\.id)
        if isSelected {
            selection.formUnion(identifiers)
        } else {
            selection.subtract(identifiers)
        }
    }

    /// Shows the suggestions for a scan, analysing only what has not been analysed yet.
    /// `liveScanIDs` names the scans still held in memory; results for others are dropped.
    func show(scanID: UUID?, root: FileNode?, liveScanIDs: Set<UUID>) async {
        visibleScanID = scanID
        candidatesByScan = candidatesByScan.filter { liveScanIDs.contains($0.key) }
        rebuild()

        async let knownLocations: Void = measureKnownLocationsIfNeeded()
        async let scanFindings: Void = analyzeIfNeeded(scanID: scanID, root: root)
        _ = await (knownLocations, scanFindings)
    }

    /// Discards what is known about the visible scan and the known locations, then looks again.
    func refresh(scanID: UUID?, root: FileNode?, liveScanIDs: Set<UUID>) async {
        guard !isCleaning else { return }
        generation += 1
        knownCandidates = nil
        isMeasuringKnownLocations = false
        analysesInFlight = []
        if let scanID {
            candidatesByScan[scanID] = nil
        }
        outcome = nil
        await show(scanID: scanID, root: root, liveScanIDs: liveScanIDs)
    }

    /// Removes the selection, to the Bin wherever that is possible, and returns what
    /// is gone.
    func removeSelection() async -> [CleanupCandidate] {
        guard !isCleaning else { return [] }
        isCleaning = true
        defer { isCleaning = false }

        let remover = CleanupRemover(
            homePath: FileManager.default.homeDirectoryForCurrentUser.path,
            deletesCachesDirectly: settings.deletesCachesDirectly
        )
        var removed: [CleanupCandidate] = []
        var movedCount = 0
        var failedTitles: [String] = []
        for candidate in selectedCandidates {
            do {
                if try await remover.remove(candidate) == .movedToBin {
                    movedCount += 1
                }
                removed.append(candidate)
            } catch {
                failedTitles.append(candidate.title)
            }
        }

        let isGone: (CleanupCandidate) -> Bool = { candidate in
            removed.contains { $0.id == candidate.id || $0.contains(candidate) }
        }
        knownCandidates?.removeAll(where: isGone)
        for scanID in candidatesByScan.keys {
            candidatesByScan[scanID]?.removeAll(where: isGone)
        }
        if movedCount > 0, knownCandidates != nil {
            // The Bin just grew; show what it holds now.
            let bin = await makeScanner().binCandidates()
            knownCandidates?.removeAll { $0.category == .bin }
            knownCandidates?.append(contentsOf: bin)
        }
        rebuild()
        selection.subtract(removed.map(\.id))
        outcome = CleanupOutcome(
            movedCount: movedCount,
            deletedCount: removed.count - movedCount,
            byteCount: removed.reduce(0) { $0 + $1.byteCount },
            failedTitles: failedTitles
        )
        return removed
    }

    func dismissOutcome() {
        outcome = nil
    }

    // MARK: - Analysis

    private func measureKnownLocationsIfNeeded() async {
        guard knownCandidates == nil, !isMeasuringKnownLocations else { return }
        isMeasuringKnownLocations = true
        pendingAnalysisCount += 1
        defer { pendingAnalysisCount -= 1 }

        let startedIn = generation
        let candidates = await makeScanner().knownLocationCandidates()
        guard startedIn == generation else { return }

        isMeasuringKnownLocations = false
        knownCandidates = candidates.map(resolvingAppName)
        selection.formUnion(candidates.filter(\.isRecommended).map(\.id))
        rebuild()
    }

    private func analyzeIfNeeded(scanID: UUID?, root: FileNode?) async {
        guard let scanID, let root, candidatesByScan[scanID] == nil,
              analysesInFlight.insert(scanID).inserted
        else { return }
        pendingAnalysisCount += 1
        defer { pendingAnalysisCount -= 1 }

        let startedIn = generation
        let candidates = await makeScanner().candidates(in: root)
        guard startedIn == generation else { return }

        analysesInFlight.remove(scanID)
        candidatesByScan[scanID] = candidates
        selection.formUnion(candidates.filter(\.isRecommended).map(\.id))
        rebuild()
    }

    private func makeScanner() -> CleanupScanner {
        CleanupScanner(
            homePath: FileManager.default.homeDirectoryForCurrentUser.path,
            runningBundleIdentifiers: Set(
                NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier)
            )
        )
    }

    private func rebuild() {
        let scanCandidates = visibleScanID.flatMap { candidatesByScan[$0] }
        hasResults = knownCandidates != nil || scanCandidates != nil

        let visible = ((knownCandidates ?? []) + (scanCandidates ?? []))
            .filter { !settings.isExcluded($0.path) }
        var grouped = Dictionary(grouping: visible, by: \.category)
        for (category, group) in grouped {
            grouped[category] = group.sorted { lhs, rhs in
                if category == .worktrees || category == .branches || category == .snapshots {
                    // Repository by repository, the longest untouched first.
                    return (lhs.group ?? "", lhs.lastModified, lhs.title)
                        < (rhs.group ?? "", rhs.lastModified, rhs.title)
                }
                return lhs.byteCount > rhs.byteCount
            }
        }
        candidatesByCategory = grouped
    }

    /// Cache folders are usually named after a bundle identifier; show the app's name.
    private func resolvingAppName(_ candidate: CleanupCandidate) -> CleanupCandidate {
        guard candidate.category == .appCaches,
              let appURL = NSWorkspace.shared.urlForApplication(
                  withBundleIdentifier: candidate.title
              )
        else { return candidate }

        var resolved = candidate
        resolved.title = appURL.deletingPathExtension().lastPathComponent
        resolved.detail = candidate.title
        return resolved
    }
}

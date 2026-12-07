import Foundation
import Observation

@MainActor
@Observable
final class DuplicatesModel {
    private(set) var groups: [DuplicateGroup] = []
    private(set) var selection: Set<String> = []
    private(set) var isSearching = false
    private(set) var progress = DuplicateFinder.Progress()
    /// Whether the visible scan has been searched, as opposed to having no duplicates.
    private(set) var hasResults = false

    /// Comparing files reads them, so results are kept per scan.
    @ObservationIgnored
    private var groupsByScan: [UUID: [DuplicateGroup]] = [:]
    @ObservationIgnored
    private var visibleScanID: UUID?
    @ObservationIgnored
    private var searchTask: Task<Void, Never>?

    var reclaimableByteCount: Int64 {
        groups.reduce(0) { $0 + $1.reclaimableByteCount }
    }

    var selectedFiles: [DuplicateFile] {
        groups.flatMap(\.files).filter { selection.contains($0.path) }
    }

    /// What removing the selection would free, which is less than its size when it
    /// has clones of copies that stay.
    var selectedByteCount: Int64 {
        groups.reduce(0) { $0 + $1.freedByteCount(removing: selection) }
    }

    /// Shows what is known about a scan. `liveScanIDs` names the scans still in memory.
    func show(scanID: UUID?, liveScanIDs: Set<UUID>) {
        guard scanID != visibleScanID else { return }
        cancel()
        groupsByScan = groupsByScan.filter { liveScanIDs.contains($0.key) }
        visibleScanID = scanID
        selection = []
        groups = scanID.flatMap { groupsByScan[$0] } ?? []
        hasResults = scanID.map { groupsByScan[$0] != nil } ?? false
    }

    func search(in root: FileNode, scanID: UUID, homePath: String) {
        guard !isSearching else { return }
        visibleScanID = scanID
        isSearching = true
        progress = DuplicateFinder.Progress()
        selection = []

        searchTask = Task { [weak self] in
            let found = await Self.find(in: root, homePath: homePath) { [weak self] progress in
                Task { @MainActor in
                    guard let self, self.isSearching else { return }
                    self.progress = progress
                }
            }
            guard let self, !Task.isCancelled, self.visibleScanID == scanID else { return }
            self.adopt(found, scanID: scanID)
        }
    }

    /// Takes results as those of `scanID`, as a finished search does.
    func adopt(_ found: [DuplicateGroup], scanID: UUID) {
        visibleScanID = scanID
        groupsByScan[scanID] = found
        groups = found
        selection = []
        hasResults = true
        isSearching = false
    }

    func cancel() {
        searchTask?.cancel()
        searchTask = nil
        isSearching = false
    }

    func isSelected(_ file: DuplicateFile) -> Bool {
        selection.contains(file.path)
    }

    /// The selected copies that can go: those of groups in which every file, the ones
    /// that stay included, is still as it was when it was compared.
    func verifiedSelection() -> [DuplicateFile] {
        groups
            .filter { group in group.files.contains { selection.contains($0.path) } }
            .filter { group in group.files.allSatisfy(\.isUnchanged) }
            .flatMap { group in group.files.filter { selection.contains($0.path) } }
    }

    /// Selects or deselects a copy. Selecting the last unselected copy of a group is
    /// refused: one always stays.
    @discardableResult
    func setSelected(_ isSelected: Bool, for file: DuplicateFile) -> Bool {
        guard isSelected else {
            selection.remove(file.path)
            return true
        }
        guard let group = groups.first(where: { $0.files.contains(file) }),
              group.files.contains(where: { $0.path != file.path && !selection.contains($0.path) })
        else { return false }
        selection.insert(file.path)
        return true
    }

    /// Selects every copy but the first of each group, which has the shortest path.
    func selectAllButOne() {
        selection = Set(groups.flatMap { $0.files.dropFirst().map(\.path) })
    }

    func deselectAll() {
        selection = []
    }

    func didRemove(paths: Set<String>) {
        guard !paths.isEmpty else { return }
        selection.subtract(paths)
        groups = groups.compactMap { group in
            var group = group
            group.files.removeAll { paths.contains($0.path) }
            return group.files.count > 1 ? group : nil
        }
        if let visibleScanID {
            groupsByScan[visibleScanID] = groups
        }
    }

    /// Reading files blocks, so the search runs on a thread of its own.
    private static func find(
        in root: FileNode,
        homePath: String,
        progress: @escaping @Sendable (DuplicateFinder.Progress) -> Void
    ) async -> [DuplicateGroup] {
        let isCancelled = CancellationFlag()
        return await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                DispatchQueue.global(qos: .userInitiated).async {
                    continuation.resume(
                        returning: DuplicateFinder(homePath: homePath).duplicates(
                            in: root,
                            isCancelled: { isCancelled.isSet },
                            progress: progress
                        )
                    )
                }
            }
        } onCancel: {
            isCancelled.set()
        }
    }
}

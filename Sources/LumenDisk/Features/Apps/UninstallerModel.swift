import AppKit
import Observation

@MainActor
@Observable
final class UninstallerModel {
    enum SortOrder: String, CaseIterable, Identifiable {
        case size
        case lastUsed
        case name

        var id: String {
            rawValue
        }

        var title: String {
            switch self {
            case .size:
                String(localized: "Size")
            case .lastUsed:
                String(localized: "Least recently used")
            case .name:
                String(localized: "Name")
            }
        }
    }

    struct Outcome {
        var removed: [(path: String, byteCount: Int64)] = []
        var failedNames: [String] = []
    }

    private(set) var apps: [InstalledApp] = []
    private(set) var isLoading = false
    private(set) var hasLoaded = false
    var searchText = ""
    var sortOrder = SortOrder.size

    /// The app whose leftovers are shown.
    private(set) var expandedAppID: String?
    private(set) var leftovers: [AppLeftover] = []
    private(set) var isLoadingLeftovers = false
    private(set) var selectedLeftovers: Set<String> = []
    private(set) var isRemoving = false

    @ObservationIgnored
    private let inventory: AppInventory

    init(
        inventory: AppInventory = .standard(
            homePath: FileManager.default.homeDirectoryForCurrentUser.path
        )
    ) {
        self.inventory = inventory
    }

    var visibleApps: [InstalledApp] {
        let matching = searchText.isEmpty
            ? apps
            : apps.filter { $0.name.localizedStandardContains(searchText) }
        switch sortOrder {
        case .size:
            return matching
        case .lastUsed:
            // Apps macOS has never seen opened come first: they are the forgotten ones.
            return matching.sorted {
                ($0.lastUsed ?? .distantPast, $0.name) < ($1.lastUsed ?? .distantPast, $1.name)
            }
        case .name:
            return matching.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        }
    }

    var totalByteCount: Int64 {
        apps.reduce(0) { $0 + $1.byteCount }
    }

    /// What uninstalling the expanded app would free with the current selection.
    var selectedLeftoverByteCount: Int64 {
        leftovers.filter { selectedLeftovers.contains($0.path) }.reduce(0) { $0 + $1.byteCount }
    }

    func loadIfNeeded() async {
        guard !hasLoaded, !isLoading else { return }
        await reload()
    }

    func reload() async {
        guard !isLoading else { return }
        isLoading = true
        let inventory = inventory
        let ownPath = Bundle.main.bundlePath
        let found = await Self.inBackground { inventory.apps().filter { $0.path != ownPath } }
        apps = found
        isLoading = false
        hasLoaded = true
        if let expandedAppID, !found.contains(where: { $0.id == expandedAppID }) {
            collapse()
        }
    }

    /// Shows or hides what `app` left in the Library.
    func toggle(_ app: InstalledApp) async {
        if expandedAppID == app.id {
            collapse()
            return
        }
        expandedAppID = app.id
        leftovers = []
        selectedLeftovers = []
        isLoadingLeftovers = true

        let inventory = inventory
        let found = await Self.inBackground { inventory.leftovers(of: app) }
        guard expandedAppID == app.id else { return }
        leftovers = found
        selectedLeftovers = Set(found.filter { !$0.isMatchedByName }.map(\.path))
        isLoadingLeftovers = false
    }

    func isSelected(_ leftover: AppLeftover) -> Bool {
        selectedLeftovers.contains(leftover.path)
    }

    func setSelected(_ isSelected: Bool, for leftover: AppLeftover) {
        if isSelected {
            selectedLeftovers.insert(leftover.path)
        } else {
            selectedLeftovers.remove(leftover.path)
        }
    }

    func isRunning(_ app: InstalledApp) -> Bool {
        NSWorkspace.shared.runningApplications.contains { running in
            running.bundleURL?.standardizedFileURL.path == app.path
        }
    }

    /// Moves `app`, which must be the expanded one, and its selected leftovers to the
    /// Bin. An app that is open is left alone.
    func uninstall(_ app: InstalledApp) async -> Outcome {
        var outcome = Outcome()
        guard app.id == expandedAppID, app.path.hasSuffix(".app"), !isRunning(app), !isRemoving else {
            outcome.failedNames = [app.name]
            return outcome
        }
        isRemoving = true
        defer { isRemoving = false }

        let homePath = FileManager.default.homeDirectoryForCurrentUser.path
        let chosen = leftovers.filter { selectedLeftovers.contains($0.path) }
        do {
            try await FileRecycler.moveToBin(app.url)
            outcome.removed.append((app.path, app.byteCount))
        } catch {
            // Without the app gone, its settings are not leftovers.
            outcome.failedNames = [app.name]
            return outcome
        }
        for leftover in chosen {
            do {
                guard CleanupRemover.isPlausibleTarget(leftover.path, homePath: homePath) else {
                    throw CocoaError(.fileWriteNoPermission)
                }
                try await FileRecycler.moveToBin(leftover.url)
                outcome.removed.append((leftover.path, leftover.byteCount))
            } catch {
                outcome.failedNames.append(leftover.name)
            }
        }

        apps.removeAll { $0.id == app.id }
        collapse()
        return outcome
    }

    private func collapse() {
        expandedAppID = nil
        leftovers = []
        selectedLeftovers = []
        isLoadingLeftovers = false
    }

    /// Measuring folders blocks, so it stays off Swift's cooperative pool.
    private static func inBackground<T: Sendable>(_ work: @escaping @Sendable () -> T) async -> T {
        await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                continuation.resume(returning: work())
            }
        }
    }
}

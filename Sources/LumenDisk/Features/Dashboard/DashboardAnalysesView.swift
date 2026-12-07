import SwiftUI

/// The tools' latest results side by side. Each tool runs when asked: they read the
/// disk, and some start other programs, so the overview does not run them by itself.
struct DashboardAnalysesView: View {
    let model: DiskBrowserModel

    private var cleanup: CleanupModel {
        model.cleanup
    }

    private var duplicates: DuplicatesModel {
        model.duplicates
    }

    private var uninstaller: UninstallerModel {
        model.uninstaller
    }

    var body: some View {
        DashboardSection(title: String(localized: "Analyses")) {
            Button("Run All", action: runAll)
                .buttonStyle(.link)
                .disabled(!canRunAnything)
                .help("Run the analyses that have no result yet")
        } content: {
            HStack(alignment: .top, spacing: 0) {
                cleanupCell
                Divider()
                duplicatesCell
                Divider()
                appsCell
            }
            // As tall as the tallest cell, so the separators have a height to take.
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: - Cleanup

    private var cleanupCell: some View {
        DashboardAnalysisCell(
            section: .cleanup,
            byteCount: cleanup.hasResults ? cleanup.totalByteCount : nil,
            detail: cleanupDetail,
            isWorking: cleanup.isAnalyzing && !cleanup.hasResults,
            actionTitle: cleanup.hasResults ? String(localized: "Review") : String(localized: "Analyse"),
            action: cleanup.hasResults ? { model.section = .cleanup } : analyseCleanup
        )
    }

    private var cleanupDetail: String {
        if cleanup.isAnalyzing && !cleanup.hasResults {
            return String(localized: "Measuring caches and build files…")
        }
        guard cleanup.hasResults else {
            return String(localized: "Caches, build files, finished worktrees, and more that can go.")
        }
        let largest = cleanup.visibleCategories
            .map { (title: $0.title, byteCount: cleanup.byteCount(of: $0)) }
            .filter { $0.byteCount > 0 }
            .sorted { $0.byteCount > $1.byteCount }
            .prefix(2)
            .map { "\($0.title), \($0.byteCount.formatted(.byteCount(style: .file)))" }
        return largest.isEmpty
            ? String(localized: "Nothing worth removing was found.")
            : String(localized: "Could go. Largest: \(largest.joined(separator: "; ")).")
    }

    private func analyseCleanup() {
        Task { await model.showCleanup() }
    }

    // MARK: - Duplicates

    private var duplicatesCell: some View {
        DashboardAnalysisCell(
            section: .duplicates,
            byteCount: duplicates.hasResults && !duplicates.groups.isEmpty ? duplicates.reclaimableByteCount : nil,
            word: duplicates.hasResults && duplicates.groups.isEmpty ? String(localized: "None") : nil,
            detail: duplicatesDetail,
            isWorking: duplicates.isSearching,
            actionTitle: duplicates.hasResults ? String(localized: "Review") : String(localized: "Find Duplicates"),
            isActionDisabled: model.root == nil,
            action: duplicates.hasResults ? { model.section = .duplicates } : findDuplicates
        )
    }

    private var duplicatesDetail: String {
        if duplicates.isSearching {
            let progress = duplicates.progress
            return String(localized: "Compared \(progress.checkedByteCount.formatted(.byteCount(style: .file))) of \(progress.totalByteCount.formatted(.byteCount(style: .file)))…")
        }
        guard model.root != nil else {
            return String(localized: "Scan a folder first: Lumen compares the files of a scan.")
        }
        guard duplicates.hasResults else {
            return String(localized: "Files of 1 MB or more in \(model.rootTitle) with identical contents.")
        }
        let count = duplicates.groups.count
        if count == 0 {
            return String(localized: "No two files of 1 MB or more in \(model.rootTitle) are identical.")
        }
        let sets = count == 1 ? String(localized: "1 set") : String(localized: "\(count.formatted()) sets")
        return String(localized: "In extra copies, across \(sets) of identical files.")
    }

    private func findDuplicates() {
        guard let root = model.root, let scanID = model.activeScanID else { return }
        duplicates.search(
            in: root,
            scanID: scanID,
            homePath: FileManager.default.homeDirectoryForCurrentUser.path
        )
    }

    // MARK: - Apps

    private var appsCell: some View {
        DashboardAnalysisCell(
            section: .apps,
            byteCount: uninstaller.hasLoaded ? uninstaller.totalByteCount : nil,
            detail: appsDetail,
            isWorking: uninstaller.isLoading && !uninstaller.hasLoaded,
            actionTitle: uninstaller.hasLoaded ? String(localized: "Review") : String(localized: "Measure Apps"),
            action: uninstaller.hasLoaded ? { model.section = .apps } : measureApps
        )
    }

    private var appsDetail: String {
        if uninstaller.isLoading && !uninstaller.hasLoaded {
            return String(localized: "Measuring the apps installed…")
        }
        guard uninstaller.hasLoaded else {
            return String(localized: "The apps installed, and what each one takes.")
        }
        let count = uninstaller.apps.count
        guard let largest = uninstaller.apps.max(by: { $0.byteCount < $1.byteCount }) else {
            return String(localized: "No apps found.")
        }
        let apps = count == 1 ? String(localized: "1 app") : String(localized: "\(count.formatted()) apps")
        let size = largest.byteCount.formatted(.byteCount(style: .file))
        return String(localized: "In \(apps). The largest is \(largest.name), \(size).")
    }

    private func measureApps() {
        Task { await uninstaller.loadIfNeeded() }
    }

    // MARK: - All

    private var canRunAnything: Bool {
        (!cleanup.hasResults && !cleanup.isAnalyzing)
            || (!duplicates.hasResults && !duplicates.isSearching && model.root != nil)
            || (!uninstaller.hasLoaded && !uninstaller.isLoading)
    }

    private func runAll() {
        if !cleanup.hasResults, !cleanup.isAnalyzing {
            analyseCleanup()
        }
        if !duplicates.hasResults, !duplicates.isSearching {
            findDuplicates()
        }
        if !uninstaller.hasLoaded, !uninstaller.isLoading {
            measureApps()
        }
    }
}

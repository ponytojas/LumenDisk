import SwiftUI

struct CleanupView: View {
    let model: DiskBrowserModel

    @State private var isConfirming = false

    private var cleanup: CleanupModel {
        model.cleanup
    }

    var body: some View {
        VStack(spacing: 0) {
            CleanupHeaderView(
                cleanup: cleanup,
                refresh: refresh,
                remove: { isConfirming = true }
            )
            Divider()

            if let outcome = cleanup.outcome {
                CleanupOutcomeBanner(
                    outcome: outcome,
                    openBin: model.openBin,
                    dismiss: cleanup.dismissOutcome
                )
                .transition(.opacity)
                Divider()
            }

            content
                // An empty state is only as tall as its text; without this the header
                // would drift to the middle of the window.
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .motion(AppMotion.layout, value: cleanup.outcome == nil)
        // Results are kept per scan, so this only does work the first time.
        .task(id: model.activeScanID) {
            await model.showCleanup()
        }
        .onChange(of: model.settings.excludedPaths) {
            cleanup.exclusionsChanged()
        }
        .confirmationDialog(confirmationTitle, isPresented: $isConfirming) {
            Button(permanentTitles.isEmpty ? "Move to Bin" : "Remove", role: .destructive, action: remove)
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(confirmationMessage)
        }
    }

    @ViewBuilder
    private var content: some View {
        if cleanup.isAnalyzing && !cleanup.hasResults {
            ProgressView("Looking for things to clean up…")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if cleanup.visibleCategories.isEmpty && model.root != nil {
            ContentUnavailableView(
                "Nothing to clean up",
                systemImage: "sparkles",
                description: Text("Nothing worth removing was found.")
            )
        } else {
            ScrollView {
                LazyVStack(spacing: AppTheme.sectionSpacing) {
                    ForEach(cleanup.visibleCategories) { category in
                        CleanupCategorySection(
                            cleanup: cleanup,
                            category: category,
                            showInFinder: model.openInFinder
                        )
                    }

                    if model.root == nil {
                        CleanupScanPrompt(
                            isScanning: model.isScanning,
                            showHome: model.showHome,
                            chooseFolder: model.presentFolderPicker
                        )
                    }
                }
                .padding(AppTheme.outerPadding)
                // A section opening or closing moves the ones below it.
                .motion(AppMotion.layout, value: cleanup.collapsedCategories)
            }
            .disabled(cleanup.isCleaning)
        }
    }

    private var permanentTitles: [String] {
        cleanup.selectedCandidates.filter(cleanup.isRemovedPermanently).map(\.title)
    }

    private var confirmationTitle: String {
        let count = cleanup.selectedCandidates.count
        let items = count == 1 ? String(localized: "1 item") : String(localized: "\(count) items")
        return permanentTitles.isEmpty
            ? String(localized: "Move \(items) to the Bin?")
            : String(localized: "Remove \(items)?")
    }

    private var confirmationMessage: String {
        let size = cleanup.selectedByteCount.formatted(.byteCount(style: .file))
        let permanent = permanentTitles
        if permanent.isEmpty {
            return String(localized: "\(size) will be moved. Nothing is deleted until you empty the Bin, and you can put items back from there.")
        }
        let names = permanent.prefix(4).joined(separator: ", ")
        let extra = permanent.count > 4 ? String(localized: " and \(permanent.count - 4) more") : ""
        let rest = permanent.count == cleanup.selectedCandidates.count
            ? ""
            : String(localized: " Everything else moves to the Bin.")
        return String(localized: "\(size) in total. Deleted for good, with no way to put them back: \(names)\(extra).\(rest)")
    }

    private func refresh() {
        Task { await model.refreshCleanup() }
    }

    private func remove() {
        Task { await model.removeCleanupSelection() }
    }
}

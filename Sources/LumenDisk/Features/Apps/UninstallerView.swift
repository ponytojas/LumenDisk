import SwiftUI

struct UninstallerView: View {
    let model: DiskBrowserModel

    @State private var appToUninstall: InstalledApp?

    private var uninstaller: UninstallerModel {
        model.uninstaller
    }

    var body: some View {
        @Bindable var uninstaller = uninstaller

        VStack(spacing: 0) {
            ToolHeaderView(
                title: String(localized: "Apps"),
                subtitle: String(localized: "Remove an app together with what it left in your Library.")
            ) {
                if uninstaller.isLoading {
                    ProgressView()
                        .controlSize(.small)
                }
                if uninstaller.hasLoaded {
                    Text("\(uninstaller.apps.count) apps · \(uninstaller.totalByteCount.formatted(.byteCount(style: .file)))")
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
                Picker("Sort by", selection: $uninstaller.sortOrder) {
                    ForEach(UninstallerModel.SortOrder.allCases) { order in
                        Text(order.title).tag(order)
                    }
                }
                .labelsHidden()
                .frame(width: 190)
                Button("Refresh", systemImage: "arrow.clockwise") {
                    Task { await uninstaller.reload() }
                }
                .labelStyle(.iconOnly)
                .help("List the apps again")
                .disabled(uninstaller.isLoading)
            }
            Divider()

            content
                // An empty state is only as tall as its text; without this the header
                // would drift to the middle of the window.
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .searchable(text: $uninstaller.searchText, prompt: "Filter apps")
        .task {
            await uninstaller.loadIfNeeded()
        }
        .confirmationDialog(
            "Uninstall \(appToUninstall?.name ?? "")?",
            isPresented: Binding { appToUninstall != nil } set: { if !$0 { appToUninstall = nil } },
            presenting: appToUninstall
        ) { app in
            Button("Move to Bin", role: .destructive) {
                Task { await model.uninstall(app) }
            }
            Button("Cancel", role: .cancel) {}
        } message: { app in
            let size = (app.byteCount + uninstaller.selectedLeftoverByteCount)
                .formatted(.byteCount(style: .file))
            let count = uninstaller.selectedLeftovers.count
            Text("The app and \(count == 1 ? String(localized: "1 item") : String(localized: "\(count) items")) it left behind, \(size) in all, move to the Bin. You can put them back from there.")
        }
    }

    @ViewBuilder
    private var content: some View {
        if !uninstaller.hasLoaded {
            ProgressView("Measuring apps…")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if uninstaller.visibleApps.isEmpty {
            if uninstaller.searchText.isEmpty {
                ContentUnavailableView("No apps found", systemImage: "square.grid.2x2")
            } else {
                ContentUnavailableView.search(text: uninstaller.searchText)
            }
        } else {
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(uninstaller.visibleApps) { app in
                        InstalledAppRowView(
                            app: app,
                            uninstaller: uninstaller,
                            showInFinder: model.openInFinder,
                            uninstall: { appToUninstall = app }
                        )
                        Divider()
                            .padding(.leading, 64)
                    }
                }
            }
            .disabled(uninstaller.isRemoving)
        }
    }
}

import SwiftUI

/// The things people open the app to do, as a row of tiles.
struct DashboardActionsView: View {
    let model: DiskBrowserModel
    /// Six fit in a row of a wide window; a narrow one takes them three by three.
    let columnCount: Int

    var body: some View {
        let columns = Array(repeating: GridItem(.flexible(), spacing: AppTheme.itemSpacing), count: columnCount)

        LazyVGrid(columns: columns, spacing: AppTheme.itemSpacing) {
            Group {
                DashboardActionCell(
                    title: String(localized: "Startup Disk"),
                    subtitle: subtitle(forPath: "/"),
                    systemImage: "internaldrive",
                    action: model.showStartupDisk
                )
                DashboardActionCell(
                    title: String(localized: "Home"),
                    subtitle: subtitle(forPath: FileManager.default.homeDirectoryForCurrentUser.path),
                    systemImage: "house",
                    action: model.showHome
                )
                DashboardActionCell(
                    title: String(localized: "Choose Folder…"),
                    subtitle: String(localized: "Scan any folder"),
                    systemImage: "folder",
                    action: model.presentFolderPicker
                )
            }
            .disabled(!model.canStartScan)

            DashboardActionCell(
                title: String(localized: "Update"),
                subtitle: model.root == nil ? String(localized: "Nothing scanned yet") : String(localized: "Read what changed"),
                systemImage: "arrow.clockwise",
                action: model.update
            )
            .disabled(model.root == nil || !model.canStartScan)

            DashboardActionCell(
                title: String(localized: "Clean Up"),
                subtitle: String(localized: "Caches and builds"),
                systemImage: AppSection.cleanup.systemImage
            ) {
                model.section = .cleanup
            }

            DashboardActionCell(
                title: String(localized: "Open Bin"),
                subtitle: String(localized: "Review before emptying"),
                systemImage: "trash",
                action: model.openBin
            )
        }
    }

    private func subtitle(forPath path: String) -> String {
        let date = model.record(forPath: path)?.date ?? model.savedEntry(forPath: path)?.date
        guard let date else { return String(localized: "Scan it") }
        return String(localized: "Scanned \(date.formatted(.relative(presentation: .named)))")
    }
}

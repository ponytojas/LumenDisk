import SwiftUI

/// The app's home: the disk, the latest scans, what the tools found, and shortcuts.
struct DashboardView: View {
    let model: DiskBrowserModel

    /// Below this the sections stack in one column instead of sitting side by side.
    private static let twoColumnWidth: Double = 780

    @State private var width: Double = 1_000

    private var isWide: Bool {
        width >= Self.twoColumnWidth
    }

    private var columns: AnyLayout {
        isWide
            ? AnyLayout(HStackLayout(alignment: .top, spacing: DashboardStyle.gutter))
            : AnyLayout(VStackLayout(spacing: DashboardStyle.sectionSpacing))
    }

    var body: some View {
        VStack(spacing: 0) {
            ToolHeaderView(
                title: AppSection.dashboard.title,
                subtitle: Date.now.formatted(.dateTime.weekday(.wide).day().month(.wide))
            ) {}
            Divider()

            ScrollView {
                content
            }
        }
        .onAppear(perform: model.refreshVolumeCapacity)
        .task(id: model.dashboard.key(scanID: model.activeScanID, root: model.root)) {
            // Duplicates are kept per scan; show the ones of the scan on screen.
            model.duplicates.show(scanID: model.activeScanID, liveScanIDs: Set(model.records.map(\.id)))
            await model.dashboard.show(root: model.root, scanID: model.activeScanID)
        }
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: DashboardStyle.sectionSpacing) {
            if let volume = model.startupVolume {
                DashboardDiskView(volume: volume, statistics: model.statistics, isWide: isWide)
            }

            DashboardActionsView(model: model, columnCount: isWide ? 6 : 3)

            columns {
                DashboardScanView(model: model)
                DashboardLargestFilesView(model: model)
            }
            .fixedSize(horizontal: false, vertical: true)

            DashboardAnalysesView(model: model)

            columns {
                DashboardTrendView(
                    statistics: model.statistics,
                    tint: AppTheme.capacityColor(usedFraction: model.startupVolume?.usedFraction ?? 0)
                )
                DashboardRecentScansView(model: model)
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .padding(AppTheme.outerPadding)
        .onGeometryChange(for: Double.self) { proxy in
            proxy.size.width
        } action: { newWidth in
            width = newWidth
        }
    }
}

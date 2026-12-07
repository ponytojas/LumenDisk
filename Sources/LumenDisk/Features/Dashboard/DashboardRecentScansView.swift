import SwiftUI

/// The latest scans, each one click from being on screen again.
struct DashboardRecentScansView: View {
    let model: DiskBrowserModel

    var body: some View {
        let scans = RecentScan.merging(records: model.records, entries: model.savedEntries)

        let shown = Array(scans.prefix(6))

        DashboardSection(title: String(localized: "Recent Scans")) {
            if scans.isEmpty {
                Text("The folders you scan are kept here, also between launches.")
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(DashboardStyle.inset)
            } else {
                VStack(spacing: 0) {
                    ForEach(shown) { scan in
                        DashboardRuleRow(
                            title: scan.title,
                            subtitle: scan.date.formatted(.relative(presentation: .named)),
                            detail: scan.growth.map(FileRowView.signed),
                            value: scan.byteCount.formatted(.byteCount(style: .file)),
                            isLast: scan.id == shown.last?.id
                        ) {
                            model.open(scan.url)
                        }
                        .help(help(for: scan))
                        .contextMenu {
                            Button("Forget This Scan", systemImage: "trash") {
                                model.forgetScan(atPath: scan.path)
                            }
                        }
                    }
                }
                .disabled(!model.canStartScan)
            }
        }
    }

    private func help(for scan: RecentScan) -> String {
        let path = PathText.abbreviated(scan.path)
        guard scan.growth != nil, let date = scan.baselineDate else { return String(localized: "Open the scan of \(path)") }
        return String(localized: "Open the scan of \(path). The change is since \(date.formatted(date: .abbreviated, time: .shortened)).")
    }
}

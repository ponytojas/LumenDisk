import SwiftUI

/// The biggest files of the scan in memory.
struct DashboardLargestFilesView: View {
    let model: DiskBrowserModel

    var body: some View {
        let files = model.dashboard.largestFiles

        DashboardSection(title: String(localized: "Largest Files")) {
            if !files.isEmpty {
                Button("See All") {
                    model.section = .largeFiles
                }
                .buttonStyle(.link)
            }
        } content: {
            if files.isEmpty {
                Text(model.root == nil ? "Listed once a folder is scanned." : "No files in this scan.")
                    .foregroundStyle(.secondary)
                    .padding(DashboardStyle.inset)
            } else {
                VStack(spacing: 0) {
                    ForEach(files) { file in
                        DashboardRuleRow(
                            title: file.name,
                            subtitle: PathText.abbreviated(file.parentPath),
                            value: file.byteCount.formatted(.byteCount(style: .file)),
                            fraction: Double(file.byteCount) / Double(max(1, files.first?.byteCount ?? 1))
                        ) {
                            model.reveal(path: file.path)
                        }
                        .help("Show \(file.name) in the map")
                    }
                }
                .padding(.bottom, DashboardStyle.inset)
            }
        }
    }
}

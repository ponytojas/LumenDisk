import SwiftUI

struct LargeFilesView: View {
    let model: DiskBrowserModel

    private var largeFiles: LargeFilesModel {
        model.largeFiles
    }

    var body: some View {
        @Bindable var largeFiles = largeFiles

        VStack(spacing: 0) {
            ToolHeaderView(
                title: String(localized: "Large Files"),
                subtitle: String(localized: "The biggest files in \(model.rootTitle.isEmpty ? String(localized: "a scan") : model.rootTitle), wherever they are.")
            ) {
                if largeFiles.isSearching {
                    ProgressView()
                        .controlSize(.small)
                }
                Picker("Kind", selection: $largeFiles.category) {
                    Text("All kinds").tag(FileCategory?.none)
                    Divider()
                    ForEach(FileCategory.fileCategories) { category in
                        Label(category.title, systemImage: category.systemImage)
                            .tag(FileCategory?.some(category))
                    }
                }
                .frame(width: 150)
                Picker("Age", selection: $largeFiles.age) {
                    ForEach(LargeFileFinder.Age.allCases) { age in
                        Text(age.title).tag(age)
                    }
                }
                .frame(width: 210)
            }
            .labelsHidden()
            Divider()

            content
                // An empty state is only as tall as its text; without this the header
                // would drift to the middle of the window.
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .task(id: largeFiles.key(scanID: model.activeScanID, root: model.root)) {
            await largeFiles.show(root: model.root, scanID: model.activeScanID)
        }
    }

    @ViewBuilder
    private var content: some View {
        if model.root == nil {
            ScanRequiredView(
                model: model,
                message: String(localized: "Lumen lists the largest files of the folder you scan.")
            )
        } else if largeFiles.files.isEmpty {
            if largeFiles.isSearching {
                ProgressView()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ContentUnavailableView(
                    "No files match",
                    systemImage: "doc.badge.arrow.up",
                    description: Text("Try another kind or a shorter age.")
                )
            }
        } else {
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(largeFiles.files) { file in
                        LargeFileRowView(
                            file: file,
                            fraction: Double(file.byteCount)
                                / Double(max(1, largeFiles.files.first?.byteCount ?? 1)),
                            model: model
                        )
                    }
                }
                .motion(AppMotion.layout, value: largeFiles.files.count)
            }
        }
    }
}

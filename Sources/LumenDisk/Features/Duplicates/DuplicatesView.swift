import SwiftUI

struct DuplicatesView: View {
    let model: DiskBrowserModel

    @State private var isConfirming = false

    private var duplicates: DuplicatesModel {
        model.duplicates
    }

    var body: some View {
        VStack(spacing: 0) {
            ToolHeaderView(
                title: String(localized: "Duplicates"),
                subtitle: String(localized: "Files with identical contents. One copy of each always stays.")
            ) {
                if !duplicates.groups.isEmpty {
                    VStack(alignment: .trailing, spacing: 2) {
                        Text(duplicates.selectedByteCount, format: .byteCount(style: .file))
                            .font(.title2.weight(.semibold))
                            .monospacedDigit()
                            .contentTransition(.numericText())
                            .motion(AppMotion.figure, value: duplicates.selectedByteCount)
                        Text("selected of \(duplicates.reclaimableByteCount.formatted(.byteCount(style: .file))) duplicated")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }

                    Button(
                        duplicates.selection.isEmpty ? "Select Extra Copies" : "Deselect All",
                        action: toggleSelection
                    )
                    .help("Selects every copy except the one with the shortest path")

                    Button("Move to Bin", systemImage: "trash") {
                        isConfirming = true
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(duplicates.selection.isEmpty)
                }
            }
            Divider()

            content
                // An empty state is only as tall as its text; without this the header
                // would drift to the middle of the window.
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .task(id: model.activeScanID) {
            duplicates.show(scanID: model.activeScanID, liveScanIDs: Set(model.records.map(\.id)))
        }
        .confirmationDialog(confirmationTitle, isPresented: $isConfirming) {
            Button("Move to Bin", role: .destructive) {
                Task { await model.moveSelectedDuplicatesToBin() }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("An identical copy of each one stays where it is. You can put these back from the Bin.")
        }
    }

    @ViewBuilder
    private var content: some View {
        if let root = model.root, let scanID = model.activeScanID {
            if duplicates.isSearching {
                searching
            } else if !duplicates.hasResults {
                ContentUnavailableView {
                    Label("Look for identical files", systemImage: "doc.on.doc")
                } description: {
                    Text("Lumen reads the files of 1 MB or more in \(model.rootTitle) that have the same length and compares their contents. Hidden folders, your Library, and app bundles are left out.")
                } actions: {
                    Button("Find Duplicates") {
                        duplicates.search(
                            in: root,
                            scanID: scanID,
                            homePath: FileManager.default.homeDirectoryForCurrentUser.path
                        )
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                }
            } else if duplicates.groups.isEmpty {
                ContentUnavailableView(
                    "No duplicates",
                    systemImage: "checkmark.circle",
                    description: Text("No two files of 1 MB or more have the same contents.")
                )
            } else {
                ScrollView {
                    LazyVStack(spacing: AppTheme.sectionSpacing) {
                        ForEach(duplicates.groups) { group in
                            DuplicateGroupView(group: group, model: model)
                        }
                    }
                    .padding(AppTheme.outerPadding)
                }
            }
        } else {
            ScanRequiredView(
                model: model,
                message: String(localized: "Lumen compares the files of the folder you scan.")
            )
        }
    }

    private var searching: some View {
        VStack(spacing: AppTheme.sectionSpacing) {
            ProgressView(value: duplicates.progress.fraction)
                .frame(maxWidth: 360)
            Text("Comparing files…")
                .font(.title3.weight(.medium))
            Text("\(duplicates.progress.checkedByteCount.formatted(.byteCount(style: .file))) of \(duplicates.progress.totalByteCount.formatted(.byteCount(style: .file)))")
            .monospacedDigit()
            .foregroundStyle(.secondary)
            Button("Stop", systemImage: "stop.fill", action: duplicates.cancel)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var confirmationTitle: String {
        let count = duplicates.selection.count
        return count == 1
            ? String(localized: "Move 1 copy to the Bin?")
            : String(localized: "Move \(count) copies to the Bin?")
    }

    private func toggleSelection() {
        if duplicates.selection.isEmpty {
            duplicates.selectAllButOne()
        } else {
            duplicates.deselectAll()
        }
    }
}

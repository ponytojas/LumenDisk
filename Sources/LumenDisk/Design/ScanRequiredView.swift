import SwiftUI

/// Shown by tools that work on a scan when there is none yet.
struct ScanRequiredView: View {
    let model: DiskBrowserModel
    let message: String

    var body: some View {
        ContentUnavailableView {
            Label("Scan a folder first", systemImage: "circle.hexagongrid")
        } description: {
            Text(message)
        } actions: {
            if model.isScanning || model.isLoadingSavedScan {
                ProgressView()
            } else {
                Button("Scan Home", action: model.showHome)
                    .buttonStyle(.borderedProminent)
                Button("Choose Folder…", action: model.presentFolderPicker)
            }
        }
    }
}

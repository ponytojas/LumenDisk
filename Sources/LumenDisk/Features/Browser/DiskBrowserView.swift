import QuickLook
import SwiftUI

struct DiskBrowserView: View {
    @Bindable var model: DiskBrowserModel

    @State private var spaceBar = SpaceBarMonitor()
    /// An update that has just ended is still on screen, saying how it went.
    @State private var showsUpdateOutcome = false

    var body: some View {
        NavigationSplitView {
            ScanSidebarView(model: model)
                .navigationSplitViewColumnWidth(min: 220, ideal: 240, max: 300)
        } detail: {
            ZStack {
                if showsProgress {
                    ScanProgressView(model: model)
                        .transition(.opacity)
                } else {
                    detail
                        .transition(.opacity)
                }
            }
            .motion(AppMotion.screen, value: showsProgress)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(.background)
            .toolbar {
                ToolbarItem(placement: .navigation) {
                    Button("Back", systemImage: "chevron.left", action: model.goBack)
                        .disabled(!canGoBack)
                        .help("Back to the enclosing folder")
                }

                ToolbarItemGroup {
                    if model.isScanning || model.isUpdating {
                        Button("Stop", systemImage: "stop.fill", action: model.stopScanning)
                            .help(model.isUpdating ? "Stop updating" : "Stop scanning")
                    } else {
                        Button("Update", systemImage: "arrow.clockwise", action: model.update)
                            .disabled(model.root == nil || !model.canStartScan)
                            .help("Read again the folders that changed since this scan")
                    }

                    Button("Open Folder", systemImage: "folder", action: model.presentFolderPicker)
                        .disabled(!model.canStartScan)
                        .help("Choose a folder to scan")
                }
            }
        }
        .quickLookPreview($model.quickLookURL)
        .alert(item: $model.activeError) { error in
            Alert(
                title: Text(error.title),
                message: Text(error.message),
                dismissButton: .default(Text("OK"))
            )
        }
        .task {
            await model.restoreSavedScans()
        }
        .onAppear {
            spaceBar.start(model.toggleQuickLook)
        }
        .onDisappear {
            spaceBar.stop()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            model.appDidBecomeActive()
        }
        .onChange(of: model.settings.updatesAutomatically) {
            model.watchActiveScan()
        }
        .onChange(of: model.isUpdating) { _, isUpdating in
            // An update is often over in an instant. Its result waits a moment behind
            // the screen that says how it went, or that screen would only flicker.
            guard !isUpdating, model.updateProgress.isComplete else { return }
            showsUpdateOutcome = true
            Task {
                try? await Task.sleep(for: Self.updateOutcomeDuration)
                showsUpdateOutcome = false
            }
        }
    }

    private static let updateOutcomeDuration = Duration.milliseconds(900)

    /// A scan takes over the map's screen, and an update the user asked for takes
    /// over whichever screen it was asked from, and gives it back when it ends.
    private var showsProgress: Bool {
        model.isUpdating || showsUpdateOutcome || (model.isScanning && model.section == .browser)
    }

    @ViewBuilder
    private var detail: some View {
        switch model.section {
        case .dashboard:
            DashboardView(model: model)
        case .cleanup:
            CleanupView(model: model)
        case .largeFiles:
            LargeFilesView(model: model)
        case .duplicates:
            DuplicatesView(model: model)
        case .apps:
            UninstallerView(model: model)
        case .browser:
            if model.isLoadingSavedScan {
                ProgressView("Opening the saved scan of \(model.rootTitle)…")
            } else if let currentNode = model.currentNode {
                DirectoryBrowserView(model: model, node: currentNode)
            } else {
                WelcomeView(model: model)
            }
        }
    }

    private var canGoBack: Bool {
        model.section == .browser && !showsProgress && !model.navigationPath.isEmpty
    }
}

#Preview {
    DiskBrowserView(model: DiskBrowserModel())
        .frame(width: 1200, height: 760)
}

import SwiftUI

@main
struct LumenDiskApp: App {
    static let mainWindowID = "main"

    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var settings: AppSettings
    @State private var model: DiskBrowserModel
    @State private var monitor: FreeSpaceMonitor

    init() {
        let settings = AppSettings(defaults: .standard)
        _settings = State(initialValue: settings)
        let statistics = UsageStatistics(defaults: .standard)
        _model = State(
            initialValue: DiskBrowserModel(settings: settings, statistics: statistics, store: .standard)
        )
        _monitor = State(initialValue: FreeSpaceMonitor(settings: settings, statistics: statistics))
    }

    var body: some Scene {
        Window("LumenDisk", id: Self.mainWindowID) {
            DiskBrowserView(model: model)
                .frame(minWidth: 960, minHeight: 640)
                .onAppear(perform: monitor.start)
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1280, height: 820)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("Open Folder…", systemImage: "folder") {
                    model.presentFolderPicker()
                }
                .keyboardShortcut("o")
                .disabled(!model.canStartScan)
            }

            CommandMenu("Scan") {
                Button("Update", systemImage: "arrow.clockwise") {
                    model.update()
                }
                .keyboardShortcut("r")
                .disabled(model.root == nil || !model.canStartScan)

                Button("Scan Again from Scratch", systemImage: "arrow.trianglehead.2.clockwise") {
                    model.rescan()
                }
                .keyboardShortcut("r", modifiers: [.command, .shift])
                .disabled(model.root == nil || !model.canStartScan)

                Button("Stop", systemImage: "stop.fill") {
                    model.stopScanning()
                }
                .keyboardShortcut(".")
                .disabled(!model.isScanning && !model.isUpdating)
            }

            CommandMenu("Go") {
                Button("Back", systemImage: "chevron.left") {
                    model.goBack()
                }
                .keyboardShortcut("[")
                .disabled(model.section != .browser || model.navigationPath.isEmpty)

                Divider()

                ForEach(Array(AppSection.allCases.enumerated()), id: \.element) { index, section in
                    Button(section.title, systemImage: section.systemImage) {
                        model.section = section
                    }
                    .keyboardShortcut(KeyEquivalent(Character("\(index + 1)")))
                }
            }
        }

        MenuBarExtra(isInserted: $settings.showsMenuBarItem) {
            MenuBarView(monitor: monitor)
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "internaldrive")
                Text(monitor.freeSpaceText)
            }
        }
        .menuBarExtraStyle(.window)

        Settings {
            SettingsView(settings: settings, monitor: monitor)
        }
    }
}

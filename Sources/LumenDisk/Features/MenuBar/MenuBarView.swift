import SwiftUI

/// What the menu bar item opens: the startup disk at a glance.
struct MenuBarView: View {
    let monitor: FreeSpaceMonitor

    @Environment(\.openWindow) private var openWindow

    var body: some View {
        VStack(alignment: .leading, spacing: AppTheme.contentSpacing) {
            if let volume = monitor.volume {
                VolumeCapacityView(volume: volume)
            }

            Divider()

            HStack {
                Button("Open LumenDisk", action: openMainWindow)
                    .buttonStyle(.borderedProminent)
                Spacer()
                SettingsLink {
                    Text("Settings…")
                }
                Button("Quit") {
                    NSApp.terminate(nil)
                }
            }
        }
        .padding(AppTheme.sectionSpacing)
        .frame(width: 300)
        .onAppear(perform: monitor.refresh)
    }

    private func openMainWindow() {
        openWindow(id: LumenDiskApp.mainWindowID)
        NSApp.activate(ignoringOtherApps: true)
    }
}

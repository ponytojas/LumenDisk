import SwiftUI

struct SettingsView: View {
    @Bindable var settings: AppSettings
    let monitor: FreeSpaceMonitor

    /// macOS keeps this, not the app: it can also be changed in System Settings.
    @State private var opensAtLogin = LoginItem.isEnabled
    @State private var loginItemError: String?

    var body: some View {
        TabView {
            Tab("General", systemImage: "gearshape") {
                general
            }
            Tab("Cleanup", systemImage: "sparkles") {
                cleanup
            }
        }
        .frame(width: 520, height: 380)
    }

    private var general: some View {
        Form {
            Section("Scans") {
                Toggle("Keep the scan on screen up to date", isOn: $settings.updatesAutomatically)
                Text("While LumenDisk is in front, it reads again the folders macOS reports as changed, a few seconds after they change.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("Menu bar") {
                Toggle("Show free space in the menu bar", isOn: $settings.showsMenuBarItem)
                Text("LumenDisk keeps running when its window is closed while this is on.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Toggle("Open LumenDisk at login", isOn: opensAtLoginBinding)
                if let loginItemError {
                    Text(loginItemError)
                        .font(.caption)
                        .foregroundStyle(.red)
                }
            }

            Section("Low space warning") {
                Picker("Warn me when free space falls below", selection: $settings.lowSpaceThresholdGigabytes) {
                    Text("Never").tag(0)
                    ForEach([5, 10, 20, 50, 100], id: \.self) { gigabytes in
                        Text("\(gigabytes) GB").tag(gigabytes)
                    }
                }
                .onChange(of: settings.lowSpaceThresholdGigabytes) { _, threshold in
                    if threshold > 0 {
                        monitor.requestNotificationPermission()
                    }
                    monitor.refresh()
                }
                Text("Checked once a minute while LumenDisk is running.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }

    private var opensAtLoginBinding: Binding<Bool> {
        Binding {
            opensAtLogin
        } set: { isEnabled in
            do {
                try LoginItem.setEnabled(isEnabled)
                loginItemError = nil
            } catch {
                loginItemError = String(localized: "macOS did not accept the change: \(error.localizedDescription)")
            }
            opensAtLogin = LoginItem.isEnabled
        }
    }

    private var cleanup: some View {
        Form {
            Section {
                Toggle("Delete caches and logs immediately", isOn: $settings.deletesCachesDirectly)
                Text("Developer caches, app caches, and logs are recreated on demand. Deleting them outright frees the space at once instead of when the Bin is emptied, and cannot be undone. Everything else still goes to the Bin.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("Never suggested") {
                if settings.excludedPaths.isEmpty {
                    Text("Nothing. Right-click a row in Cleanup and choose “Never Suggest This” to add it here.")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(settings.excludedPaths, id: \.self) { path in
                        HStack {
                            PathText(path: path)
                            Spacer()
                            Button("Allow Again", systemImage: "minus.circle") {
                                settings.removeExclusion(path)
                            }
                            .labelStyle(.iconOnly)
                            .buttonStyle(.borderless)
                            .help("Suggest this again")
                        }
                    }
                }
                Button("Add Folder…", action: addFolder)
            }
        }
        .formStyle(.grouped)
    }

    private func addFolder() {
        let panel = NSOpenPanel()
        panel.title = String(localized: "Choose a folder Cleanup should never suggest")
        panel.prompt = String(localized: "Exclude")
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        if panel.runModal() == .OK, let url = panel.url {
            settings.exclude(url.path)
        }
    }
}

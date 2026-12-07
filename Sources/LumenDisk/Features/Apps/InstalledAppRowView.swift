import SwiftUI

struct InstalledAppRowView: View {
    let app: InstalledApp
    let uninstaller: UninstallerModel
    let showInFinder: (URL) -> Void
    let uninstall: () -> Void

    @State private var isHovered = false

    private var isExpanded: Bool {
        uninstaller.expandedAppID == app.id
    }

    var body: some View {
        VStack(spacing: 0) {
            Button(action: toggle) {
                HStack(spacing: AppTheme.contentSpacing) {
                    Image(nsImage: NSWorkspace.shared.icon(forFile: app.path))
                        .resizable()
                        .frame(width: 36, height: 36)
                        .accessibilityHidden(true)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(app.name)
                            .lineLimit(1)
                        Text(detail)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }

                    Spacer(minLength: AppTheme.contentSpacing)

                    VStack(alignment: .trailing, spacing: 2) {
                        Text(app.byteCount, format: .byteCount(style: .file))
                            .monospacedDigit()
                        Text(lastUsed)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }

                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.tertiary)
                        .rotationEffect(.degrees(isExpanded ? 90 : 0))
                        .accessibilityHidden(true)
                }
                .padding(.horizontal, AppTheme.sectionSpacing)
                .padding(.vertical, AppTheme.itemSpacing)
                .background(isHovered || isExpanded ? AnyShapeStyle(.quaternary) : AnyShapeStyle(.clear))
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .onHover { isHovered = $0 }
            .accessibilityHint(isExpanded ? "Hides what it left behind" : "Shows what it left behind")
            .contextMenu {
                Button("Show in Finder", systemImage: "folder") {
                    showInFinder(app.url)
                }
            }

            if isExpanded {
                leftovers
            }
        }
    }

    @ViewBuilder
    private var leftovers: some View {
        VStack(alignment: .leading, spacing: 0) {
            if uninstaller.isLoadingLeftovers {
                ProgressView("Looking in your Library…")
                    .controlSize(.small)
                    .padding(AppTheme.sectionSpacing)
            } else if uninstaller.leftovers.isEmpty {
                Text("Nothing of this app was found in your Library.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .padding(.vertical, AppTheme.contentSpacing)
            } else {
                ForEach(uninstaller.leftovers) { leftover in
                    AppLeftoverRowView(
                        leftover: leftover,
                        isSelected: Binding {
                            uninstaller.isSelected(leftover)
                        } set: { isSelected in
                            uninstaller.setSelected(isSelected, for: leftover)
                        },
                        showInFinder: showInFinder
                    )
                }
            }

            if !uninstaller.isLoadingLeftovers {
                HStack(spacing: AppTheme.contentSpacing) {
                    Button("Uninstall…", systemImage: "trash", action: uninstall)
                        .buttonStyle(.borderedProminent)
                        .disabled(isRunning)
                    Text(
                        isRunning
                            ? "Quit \(app.name) before uninstalling it."
                            : "Frees \((app.byteCount + uninstaller.selectedLeftoverByteCount).formatted(.byteCount(style: .file))) once the Bin is emptied."
                    )
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                }
                .padding(.vertical, AppTheme.contentSpacing)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.leading, 64)
        .padding(.trailing, AppTheme.sectionSpacing)
        .background(.quinary)
    }

    private var isRunning: Bool {
        uninstaller.isRunning(app)
    }

    private var detail: String {
        [app.version.map { String(localized: "Version \($0)") }, app.bundleIdentifier]
            .compactMap(\.self)
            .joined(separator: " · ")
    }

    private var lastUsed: String {
        app.lastUsed.map { String(localized: "Used \($0.formatted(.relative(presentation: .named)))") }
            ?? String(localized: "No record of use")
    }

    private func toggle() {
        Task { await uninstaller.toggle(app) }
    }
}

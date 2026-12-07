import SwiftUI

/// The scan in memory: its size, what kinds of file fill it, and its biggest items.
struct DashboardScanView: View {
    let model: DiskBrowserModel

    private static let rowCount = 5

    var body: some View {
        DashboardSection(title: String(localized: "Current Scan")) {
            if model.root != nil {
                Button("Open Map") {
                    model.section = .browser
                }
                .buttonStyle(.link)
            }
        } content: {
            if model.isScanning {
                working(String(localized: "Scanning \(model.rootTitle)… \(model.progress.fileCount.formatted()) files so far."))
            } else if model.isLoadingSavedScan {
                working(String(localized: "Opening the saved scan of \(model.rootTitle)…"))
            } else if let root = model.root {
                summary(of: root)
            } else {
                Text("Nothing scanned yet. Pick a location above to see what fills it.")
                    .foregroundStyle(.secondary)
                    .padding(DashboardStyle.inset)
            }
        }
    }

    private func working(_ message: String) -> some View {
        HStack(spacing: AppTheme.itemSpacing) {
            ProgressView()
                .controlSize(.small)
            Text(message)
                .monospacedDigit()
                .foregroundStyle(.secondary)
        }
        .padding(DashboardStyle.inset)
    }

    @ViewBuilder
    private func summary(of root: FileNode) -> some View {
        let size = AppTheme.split(root.byteCount)

        VStack(alignment: .leading, spacing: AppTheme.compactSpacing) {
            HStack(alignment: .firstTextBaseline, spacing: 5) {
                Text(size.number)
                    .font(AppTheme.figure(34))
                    .monospacedDigit()
                    .contentTransition(.numericText())
                    .motion(AppMotion.figure, value: root.byteCount)
                Text(size.unit)
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(.secondary)
                Spacer(minLength: AppTheme.itemSpacing)
                VStack(alignment: .trailing, spacing: 2) {
                    Text(model.rootTitle)
                        .font(.headline)
                        .lineLimit(1)
                    PathText(path: root.path)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            DashboardLabel(facts(about: root))
                .foregroundStyle(.secondary)
            if !kinds.isEmpty {
                DashboardLabel(kinds)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(DashboardStyle.inset)

        if let history = model.savedEntry(forPath: root.path)?.sizeHistory, history.count > 1 {
            Divider()
            DashboardSizeHistoryView(samples: history)
                .padding(DashboardStyle.inset)
        }

        Divider()

        let shown = root.children.prefix(Self.rowCount)
        let rest = root.byteCount - shown.reduce(0) { $0 + $1.byteCount }

        VStack(spacing: 0) {
            ForEach(shown) { node in
                DashboardRuleRow(
                    title: node.name,
                    detail: share(of: node.byteCount, in: root),
                    value: node.byteCount.formatted(.byteCount(style: .file)),
                    fraction: Double(node.byteCount) / Double(max(1, root.byteCount))
                ) {
                    show(node)
                }
                .help("Show \(node.name) in the map")
            }

            if root.children.count > Self.rowCount, rest > 0 {
                DashboardRuleRow(
                    title: String(localized: "Everything else"),
                    detail: share(of: rest, in: root),
                    value: rest.formatted(.byteCount(style: .file)),
                    fraction: Double(rest) / Double(max(1, root.byteCount))
                )
                .foregroundStyle(.secondary)
            }
        }
        .padding(.bottom, DashboardStyle.inset)
    }

    private func facts(about root: FileNode) -> String {
        var facts = [
            String(localized: "\((root.indexedFileCount + root.indexedDirectoryCount).formatted(.number.notation(.compactName))) items")
        ]
        if let date = model.activeRecord?.date {
            facts.append(String(localized: "scanned \(date.formatted(.relative(presentation: .named)))"))
        }
        if let entry = model.savedEntry(forPath: root.path),
           let baselineByteCount = entry.baselineByteCount,
           let baselineDate = entry.baselineDate,
           root.byteCount != baselineByteCount {
            facts.append(
                String(localized: "\(FileRowView.signed(root.byteCount - baselineByteCount)) since \(baselineDate.formatted(.dateTime.day().month(.abbreviated)))")
            )
        }
        return facts.joined(separator: "  ·  ")
    }

    /// The kinds of file that take most of the scan, as one line.
    private var kinds: String {
        let shares = model.dashboard.typeShares
        let total = Double(max(1, shares.reduce(0) { $0 + $1.byteCount }))
        return shares.prefix(4)
            .map { "\($0.category.title) \((Double($0.byteCount) / total).formatted(.percent.precision(.fractionLength(0))))" }
            .joined(separator: "  ·  ")
    }

    private func share(of byteCount: Int64, in root: FileNode) -> String {
        (Double(byteCount) / Double(max(1, root.byteCount))).formatted(.percent.precision(.fractionLength(0)))
    }

    private func show(_ node: FileNode) {
        if node.canNavigate {
            model.showFolder(atPath: node.path)
        } else {
            model.reveal(path: node.path)
        }
    }
}

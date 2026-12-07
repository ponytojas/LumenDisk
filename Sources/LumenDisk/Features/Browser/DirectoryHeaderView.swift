import SwiftUI

struct DirectoryHeaderView: View {
    let model: DiskBrowserModel
    let node: FileNode

    var body: some View {
        VStack(alignment: .leading, spacing: AppTheme.itemSpacing) {
            BreadcrumbView(
                titles: model.breadcrumbs.map(model.title),
                navigate: model.navigateToBreadcrumb
            )

            HStack(alignment: .firstTextBaseline, spacing: AppTheme.contentSpacing) {
                Text(model.title(for: node))
                    .font(.largeTitle.bold())
                    .lineLimit(1)
                    .contentTransition(.opacity)
                    .motion(AppMotion.screen, value: node.id)

                Button("Show in Finder", systemImage: "arrow.up.forward.app", action: showInFinder)
                    .labelStyle(.iconOnly)
                    .buttonStyle(.borderless)
                    .help("Show in Finder")

                Spacer()

                if let date = model.comparisonDate {
                    Toggle(isOn: comparisonBinding) {
                        Label("Compare", systemImage: "arrow.left.arrow.right")
                    }
                    .toggleStyle(.button)
                    .disabled(model.isLoadingComparison)
                    .help("Show what grew and shrank since the scan of \(date.formatted(date: .abbreviated, time: .shortened))")
                }

                VStack(alignment: .trailing, spacing: 2) {
                    HStack(alignment: .firstTextBaseline, spacing: AppTheme.itemSpacing) {
                        if let growth = model.currentFolderGrowth, growth != 0 {
                            Text(FileRowView.signed(growth))
                                .font(.headline)
                                .monospacedDigit()
                                .foregroundStyle(AppTheme.growthColor(growth))
                        }
                        Text(node.byteCount, format: .byteCount(style: .file))
                            .font(.title2.weight(.semibold))
                            .monospacedDigit()
                            .contentTransition(.numericText())
                            .motion(AppMotion.figure, value: node.byteCount)
                    }
                    Text(summary)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(.horizontal, AppTheme.outerPadding)
        .padding(.top, AppTheme.itemSpacing)
        .padding(.bottom, AppTheme.sectionSpacing)
    }

    private var comparisonBinding: Binding<Bool> {
        Binding {
            model.comparison != nil
        } set: { _ in
            model.toggleComparison()
        }
    }

    private var summary: String {
        if let comparison = model.comparison {
            return String(localized: "since \(comparison.date.formatted(.relative(presentation: .named))), biggest growth first")
        }
        var parts = [String(localized: "\(node.indexedFileCount.formatted()) files")]
        if let date = node.lastModifiedDate {
            parts.append(String(localized: "changed \(date.formatted(.relative(presentation: .named)))"))
        }
        return parts.joined(separator: " · ")
    }

    private func showInFinder() {
        model.openInFinder(node)
    }
}

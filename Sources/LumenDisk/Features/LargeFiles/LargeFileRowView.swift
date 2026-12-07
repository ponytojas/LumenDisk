import SwiftUI

struct LargeFileRowView: View {
    let file: LargeFile
    /// Size relative to the biggest file listed, from 0 to 1.
    let fraction: Double
    let model: DiskBrowserModel

    @State private var isHovered = false

    var body: some View {
        HStack(spacing: AppTheme.contentSpacing) {
            Image(systemName: file.category.systemImage)
                .font(.title3)
                .frame(width: 24)
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 0) {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(file.name)
                            .lineLimit(1)
                            .truncationMode(.middle)
                        Spacer(minLength: AppTheme.itemSpacing)
                        Text(file.byteCount, format: .byteCount(style: .file))
                            .monospacedDigit()
                    }

                    HStack(spacing: AppTheme.compactSpacing) {
                        PathText(path: file.parentPath)
                        Spacer(minLength: AppTheme.itemSpacing)
                        if let date = file.lastModifiedDate {
                            Text(date, format: .relative(presentation: .named))
                        }
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }
                .padding(.vertical, AppTheme.itemSpacing)

                // The row's separator, which is also its bar.
                ShareRule(fraction: fraction)
            }
        }
        .padding(.horizontal, AppTheme.sectionSpacing)
        .background(isHovered ? AnyShapeStyle(.quaternary.opacity(0.6)) : AnyShapeStyle(.clear))
        .motion(AppMotion.highlight, value: isHovered)
        .contentShape(.rect)
        .onHover { isHovering in
            isHovered = isHovering
            if isHovering {
                model.pointedURL = file.url
            } else if model.pointedURL == file.url {
                model.pointedURL = nil
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAction(named: "Quick Look") {
            model.quickLook(file.url)
        }
        .accessibilityAction(named: "Show in Disk Map") {
            model.reveal(path: file.path)
        }
        .accessibilityAction(named: "Move to Bin") {
            Task { await model.moveLargeFileToBin(file) }
        }
        .contextMenu {
            Button("Quick Look", systemImage: "eye") {
                model.quickLook(file.url)
            }
            Button("Show in Finder", systemImage: "folder") {
                model.openInFinder(file.url)
            }
            Button("Show in Disk Map", systemImage: "chart.pie") {
                model.reveal(path: file.path)
            }
            Button("Copy Path", systemImage: "doc.on.doc") {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(file.path, forType: .string)
            }
            Divider()
            Button("Move to Bin", systemImage: "trash", role: .destructive) {
                Task { await model.moveLargeFileToBin(file) }
            }
        }
    }
}

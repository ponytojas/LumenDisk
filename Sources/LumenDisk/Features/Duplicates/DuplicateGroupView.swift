import SwiftUI

struct DuplicateGroupView: View {
    let group: DuplicateGroup
    let model: DiskBrowserModel

    private var duplicates: DuplicatesModel {
        model.duplicates
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: AppTheme.contentSpacing) {
                Image(systemName: FileCategory.category(forFileNamed: group.files.first?.name ?? "").systemImage)
                    .font(.title3)
                    .foregroundStyle(.tint)
                    .frame(width: 24)
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 2) {
                    Text(group.files.first?.name ?? "")
                        .font(.headline)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Text("\(group.files.count) copies · \(group.byteCountPerCopy.formatted(.byteCount(style: .file))) each")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }

                Spacer(minLength: AppTheme.contentSpacing)

                Text(group.reclaimableByteCount, format: .byteCount(style: .file))
                    .font(.headline)
                    .monospacedDigit()
                    .help("What removing every copy but one would free")
            }
            .padding(.horizontal, AppTheme.sectionSpacing)
            .padding(.vertical, AppTheme.contentSpacing)

            ForEach(group.files) { file in
                Divider()
                    .padding(.leading, 44)
                row(for: file)
            }
        }
        .background(
            Color(nsColor: .controlBackgroundColor),
            in: RoundedRectangle(cornerRadius: AppTheme.cornerRadius)
        )
        .overlay {
            RoundedRectangle(cornerRadius: AppTheme.cornerRadius)
                .strokeBorder(.separator)
        }
    }

    private func row(for file: DuplicateFile) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: AppTheme.contentSpacing) {
            Toggle(isOn: selectionBinding(for: file)) {
                Text("Select \(file.path)")
            }
            .toggleStyle(MixedCheckboxStyle(isMixed: false))
            .labelsHidden()
            .disabled(isLastUnselected(file))
            .help(isLastUnselected(file) ? "One copy always stays" : "")

            VStack(alignment: .leading, spacing: 2) {
                PathText(path: file.parentPath)
                if file.name != group.files.first?.name {
                    Text(file.name)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
            }

            Spacer(minLength: AppTheme.contentSpacing)

            if group.sharesStorage(file) {
                Label("Clone", systemImage: "square.on.square.dashed")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .help("Shares its storage with another copy here. Removing it frees space only once every clone is gone.")
            }

            if let date = file.lastModifiedDate {
                Text(date, format: .relative(presentation: .named))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, AppTheme.sectionSpacing)
        .padding(.vertical, AppTheme.itemSpacing)
        .contentShape(.rect)
        .onTapGesture {
            duplicates.setSelected(!duplicates.isSelected(file), for: file)
        }
        .onHover { isHovering in
            if isHovering {
                model.pointedURL = file.url
            } else if model.pointedURL == file.url {
                model.pointedURL = nil
            }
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
        }
    }

    private func isLastUnselected(_ file: DuplicateFile) -> Bool {
        !duplicates.isSelected(file)
            && group.files.allSatisfy { $0.path == file.path || duplicates.isSelected($0) }
    }

    private func selectionBinding(for file: DuplicateFile) -> Binding<Bool> {
        Binding {
            duplicates.isSelected(file)
        } set: { isSelected in
            duplicates.setSelected(isSelected, for: file)
        }
    }
}

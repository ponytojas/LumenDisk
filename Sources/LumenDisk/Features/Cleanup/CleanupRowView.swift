import SwiftUI

struct CleanupRowView: View {
    let candidate: CleanupCandidate
    @Binding var isSelected: Bool
    let showInFinder: (URL) -> Void
    let neverSuggest: () -> Void

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: AppTheme.contentSpacing) {
            Toggle(isOn: $isSelected) {
                Text("Select \(candidate.title)")
            }
            .toggleStyle(MixedCheckboxStyle(isMixed: false))
            .labelsHidden()

            VStack(alignment: .leading, spacing: 3) {
                Text(candidate.title)
                    .lineLimit(1)
                    .truncationMode(.middle)

                Text(candidate.detail)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)

                if let secondaryDetail = candidate.secondaryDetail {
                    Text(secondaryDetail)
                        .font(.subheadline)
                        .foregroundStyle(.tertiary)
                        .lineLimit(1)
                }

                if !candidate.notes.isEmpty {
                    HStack(spacing: AppTheme.contentSpacing) {
                        ForEach(candidate.notes, id: \.self) { note in
                            CleanupNoteChip(note: note)
                        }
                    }
                    .padding(.top, 2)
                }
            }

            Spacer(minLength: AppTheme.contentSpacing)

            VStack(alignment: .trailing, spacing: 3) {
                // Branches and snapshots have no size Lumen can know.
                if candidate.byteCount > 0 || candidate.removal == .moveToBin {
                    Text(candidate.byteCount, format: .byteCount(style: .file))
                        .monospacedDigit()
                }
                if let date = candidate.lastModifiedDate {
                    Text(date, format: .relative(presentation: .named))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .help("Last change inside: \(date.formatted(date: .abbreviated, time: .shortened))")
                }
            }
        }
        .padding(.horizontal, AppTheme.sectionSpacing)
        .padding(.vertical, AppTheme.itemSpacing)
        .contentShape(.rect)
        .onTapGesture {
            isSelected.toggle()
        }
        .contextMenu {
            if candidate.hasLocation {
                Button("Show in Finder", systemImage: "folder") {
                    showInFinder(candidate.url)
                }
                Button("Copy Path", systemImage: "doc.on.doc") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(candidate.path, forType: .string)
                }
            }
            if candidate.removal == .moveToBin {
                Divider()
                Button("Never Suggest This", systemImage: "eye.slash", action: neverSuggest)
            }
        }
    }
}

import SwiftUI

struct AppLeftoverRowView: View {
    let leftover: AppLeftover
    @Binding var isSelected: Bool
    let showInFinder: (URL) -> Void

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: AppTheme.contentSpacing) {
            Toggle(isOn: $isSelected) {
                Text("Select \(leftover.name)")
            }
            .toggleStyle(MixedCheckboxStyle(isMixed: false))
            .labelsHidden()

            VStack(alignment: .leading, spacing: 2) {
                Text(leftover.name)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Text("~/Library/\(leftover.location)")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            if leftover.isMatchedByName {
                CleanupNoteChip(
                    note: .neutral(
                        String(localized: "Matched by name"),
                        String(localized: "Found by the app's name, not its identifier. Check it belongs to this app before selecting it.")
                    )
                )
            }

            Spacer(minLength: AppTheme.contentSpacing)

            Text(leftover.byteCount, format: .byteCount(style: .file))
                .monospacedDigit()
        }
        .padding(.vertical, 6)
        .contentShape(.rect)
        .onTapGesture {
            isSelected.toggle()
        }
        .contextMenu {
            Button("Show in Finder", systemImage: "folder") {
                showInFinder(leftover.url)
            }
        }
    }
}

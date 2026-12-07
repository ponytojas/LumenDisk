import SwiftUI

struct CleanupNoteChip: View {
    let note: CleanupNote

    var body: some View {
        // The symbol carries the tone; the words stay in the text's own colour.
        Label {
            Text(note.text)
                .foregroundStyle(.secondary)
        } icon: {
            Image(systemName: systemImage)
                .foregroundStyle(color)
        }
        .font(.caption)
        .lineLimit(1)
        .help(note.explanation ?? note.text)
    }

    private var systemImage: String {
        switch note.tone {
        case .reassuring:
            "checkmark.circle.fill"
        case .caution:
            "exclamationmark.triangle.fill"
        case .neutral:
            "info.circle.fill"
        }
    }

    private var color: Color {
        switch note.tone {
        case .reassuring:
            .green
        case .caution:
            .orange
        case .neutral:
            .secondary
        }
    }
}

import SwiftUI

struct CleanupHeaderView: View {
    let cleanup: CleanupModel
    let refresh: () -> Void
    let remove: () -> Void

    var body: some View {
        HStack(alignment: .center, spacing: AppTheme.sectionSpacing) {
            VStack(alignment: .leading, spacing: AppTheme.compactSpacing) {
                Text("Cleanup")
                    .font(.largeTitle.bold())
                Text("Review what can go. Items move to the Bin, so you can put them back, unless their row says otherwise.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            if cleanup.isAnalyzing || cleanup.isCleaning {
                ProgressView()
                    .controlSize(.small)
            }

            VStack(alignment: .trailing, spacing: 2) {
                Text(cleanup.selectedByteCount, format: .byteCount(style: .file))
                    .font(.title2.weight(.semibold))
                    .monospacedDigit()
                    .contentTransition(.numericText())
                    .motion(AppMotion.figure, value: cleanup.selectedByteCount)
                Text("selected of \(cleanup.totalByteCount.formatted(.byteCount(style: .file)))")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            Button("Refresh", systemImage: "arrow.clockwise", action: refresh)
                .labelStyle(.iconOnly)
                .help("Look again")
                .disabled(cleanup.isAnalyzing || cleanup.isCleaning)

            Button(
                cleanup.selectionIsPermanent ? "Remove…" : "Move to Bin",
                systemImage: "trash",
                action: remove
            )
            .buttonStyle(.borderedProminent)
            .disabled(cleanup.selectedCandidates.isEmpty || cleanup.isCleaning || cleanup.isAnalyzing)
        }
        .controlSize(.large)
        .padding(.horizontal, AppTheme.outerPadding)
        .padding(.top, AppTheme.itemSpacing)
        .padding(.bottom, AppTheme.sectionSpacing)
    }
}

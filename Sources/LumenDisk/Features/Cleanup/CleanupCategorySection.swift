import SwiftUI

struct CleanupCategorySection: View {
    let cleanup: CleanupModel
    let category: CleanupCategory
    let showInFinder: (URL) -> Void

    var body: some View {
        VStack(spacing: 0) {
            header

            if !isCollapsed {
                let candidates = cleanup.candidates(in: category)
                ForEach(Array(candidates.enumerated()), id: \.element.id) { index, candidate in
                    Divider()
                        .padding(.leading, 44)
                    if let group = candidate.group,
                       index == 0 || candidates[index - 1].group != group {
                        groupHeader(group)
                        Divider()
                            .padding(.leading, 44)
                    }
                    CleanupRowView(
                        candidate: candidate,
                        isSelected: selectionBinding(for: candidate),
                        showInFinder: showInFinder,
                        neverSuggest: { cleanup.neverSuggest(candidate) }
                    )
                }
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

    private var header: some View {
        HStack(spacing: AppTheme.contentSpacing) {
            Toggle(isOn: categoryBinding) {
                Text("Select all \(category.title)")
            }
            .toggleStyle(MixedCheckboxStyle(isMixed: cleanup.selectionState(of: category) == .some))
            .labelsHidden()

            Button(action: toggleCollapsed) {
                HStack(spacing: AppTheme.contentSpacing) {
                    Image(systemName: category.systemImage)
                        .font(.title3)
                        .foregroundStyle(.tint)
                        .frame(width: 24)
                        .accessibilityHidden(true)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(category.title)
                            .font(.headline)
                        Text(category.summary)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)
                    }

                    Spacer(minLength: AppTheme.contentSpacing)

                    VStack(alignment: .trailing, spacing: 2) {
                        Text(cleanup.byteCount(of: category), format: .byteCount(style: .file))
                            .font(.headline)
                            .monospacedDigit()
                            .contentTransition(.numericText())
                            .motion(AppMotion.figure, value: cleanup.byteCount(of: category))
                        Text("^[\(cleanup.candidates(in: category).count) item](inflect: true)")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }

                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.tertiary)
                        .rotationEffect(.degrees(isCollapsed ? 0 : 90))
                        .accessibilityHidden(true)
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityHint(isCollapsed ? "Shows the items" : "Hides the items")
        }
        .padding(.horizontal, AppTheme.sectionSpacing)
        .padding(.vertical, AppTheme.contentSpacing)
    }

    private func groupHeader(_ title: String) -> some View {
        Label(title, systemImage: "folder")
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.leading, 44)
            .padding(.vertical, 6)
            .background(.quinary)
            .accessibilityAddTraits(.isHeader)
    }

    private var isCollapsed: Bool {
        cleanup.collapsedCategories.contains(category)
    }

    private var categoryBinding: Binding<Bool> {
        Binding {
            cleanup.selectionState(of: category) == .all
        } set: { isSelected in
            cleanup.setSelected(isSelected, for: category)
        }
    }

    private func selectionBinding(for candidate: CleanupCandidate) -> Binding<Bool> {
        Binding {
            cleanup.isSelected(candidate)
        } set: { isSelected in
            cleanup.setSelected(isSelected, for: candidate)
        }
    }

    private func toggleCollapsed() {
        if isCollapsed {
            cleanup.collapsedCategories.remove(category)
        } else {
            cleanup.collapsedCategories.insert(category)
        }
    }
}

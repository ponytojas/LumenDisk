import SwiftUI

struct DirectoryBrowserView: View {
    @Bindable var model: DiskBrowserModel
    let node: FileNode

    /// Shared by the map and the list so hovering either one points at the other.
    @State private var highlightedSegmentID: String?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 0) {
            DirectoryHeaderView(model: model, node: node)
            Divider()

            if node.children.isEmpty {
                ContentUnavailableView(
                    "Nothing in this folder",
                    systemImage: "folder",
                    description: Text("It holds no files that Lumen could read.")
                )
            } else if model.displayedChildren.isEmpty {
                ContentUnavailableView.search(text: model.searchText)
            } else {
                HSplitView {
                    SunburstDiskMapView(
                        title: model.title(for: node),
                        root: node,
                        segments: model.diskMapSegments,
                        typeShares: model.typeShares,
                        highlightedSegmentID: $highlightedSegmentID,
                        navigate: model.navigate,
                        quickLook: quickLook,
                        openInFinder: model.openInFinder,
                        moveToBin: model.moveToBin
                    )
                    .frame(minWidth: 420, maxWidth: .infinity, maxHeight: .infinity)

                    // The list is replaced, not updated, when the folder changes, so it
                    // starts at the top and can fade in.
                    ZStack {
                        FileListView(
                            nodes: model.displayedChildren,
                            parentByteCount: node.byteCount,
                            colors: sliceColors,
                            highlightedName: highlightedName,
                            selectedName: model.selectedName,
                            moveSelection: model.moveSelection,
                            openSelection: model.openSelection,
                            goBack: model.goBack,
                            moveSelectionToBin: model.moveSelectionToBin,
                            growth: model.growth,
                            isNew: model.isNewSinceComparison,
                            hover: hoverRow,
                            navigate: model.navigate,
                            quickLook: quickLook,
                            openInFinder: model.openInFinder,
                            moveToBin: model.moveToBin
                        )
                        .id(node.id)
                        .transition(.opacity.combined(with: .offset(y: 10)))
                    }
                    .animation(reduceMotion ? nil : .smooth(duration: 0.3), value: node.id)
                    .frame(minWidth: 300, idealWidth: 380, maxWidth: 520, maxHeight: .infinity)
                }
            }
        }
        .searchable(text: $model.searchText, prompt: "Filter this folder")
        // The space bar previews whatever the pointer is on, in the map or the list.
        .onChange(of: highlightedSegmentID) {
            model.pointedURL = model.diskMapSegments
                .first { $0.id == highlightedSegmentID }?.node?.url
        }
        // The row the keyboard is on is pointed at like one under the pointer: its
        // slice lights up, and the space bar previews it.
        .onChange(of: model.selectedName) {
            if let node = model.selectedNode {
                highlightedSegmentID = node.id
            }
        }
        .onDisappear {
            model.pointedURL = nil
        }
    }

    private var innerSegments: [SunburstSegment] {
        model.diskMapSegments.filter { $0.depth == 0 }
    }

    private var sliceColors: [String: Color] {
        var colors: [String: Color] = [:]
        for segment in innerSegments {
            if let node = segment.node {
                colors[node.name] = AppTheme.visualizationColor(at: segment.colorIndex)
            }
        }
        return colors
    }

    /// The list row that owns the highlighted slice, however deep that slice is.
    private var highlightedName: String? {
        guard let highlightedSegmentID,
              let segment = model.diskMapSegments.first(where: { $0.id == highlightedSegmentID })
        else { return nil }
        return innerSegments.first { $0.id == segment.rootBranchID }?.node?.name
    }

    private func quickLook(_ node: FileNode) {
        model.quickLook(node.url)
    }

    private func hoverRow(_ node: FileNode, isHovering: Bool) {
        let identifier = node.id
        if isHovering {
            highlightedSegmentID = identifier
        } else if highlightedSegmentID == identifier {
            highlightedSegmentID = nil
        }
    }
}

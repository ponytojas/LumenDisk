import SwiftUI

struct FileListView: View {
    let nodes: [FileNode]
    let parentByteCount: Int64
    /// Slice colours by item name, for the items the disk map draws individually.
    let colors: [String: Color]
    let highlightedName: String?
    /// The row the keyboard is on.
    let selectedName: String?
    /// Arrow keys: down and up move the selection by a row.
    let moveSelection: (Int) -> Void
    let openSelection: () -> Void
    let goBack: () -> Void
    let moveSelectionToBin: () -> Void
    /// Change of an item since the earlier scan, or `nil` when nothing is compared.
    let growth: (FileNode) -> Int64?
    let isNew: (FileNode) -> Bool
    let hover: (FileNode, Bool) -> Void
    let navigate: (FileNode) -> Void
    let quickLook: (FileNode) -> Void
    let openInFinder: (FileNode) -> Void
    let moveToBin: (FileNode) -> Void

    @FocusState private var isFocused: Bool

    var body: some View {
        ScrollViewReader { proxy in
            list
                // The list takes the keys as a whole; its rows are told which is selected.
                .focusable()
                .focused($isFocused)
                .focusEffectDisabled()
                .onKeyPress(.downArrow) {
                    moveSelection(1)
                    return .handled
                }
                .onKeyPress(.upArrow) {
                    moveSelection(-1)
                    return .handled
                }
                .onKeyPress(.rightArrow) {
                    openSelection()
                    return .handled
                }
                .onKeyPress(.return) {
                    openSelection()
                    return .handled
                }
                .onKeyPress(.leftArrow) {
                    goBack()
                    return .handled
                }
                .onKeyPress(keys: [.delete]) { press in
                    guard press.modifiers.contains(.command) else { return .ignored }
                    moveSelectionToBin()
                    return .handled
                }
                .onChange(of: selectedName) {
                    if let selectedName {
                        proxy.scrollTo(selectedName)
                    }
                }
                // A new list appears for every folder opened, so the keys follow.
                .onAppear {
                    isFocused = true
                    if let selectedName {
                        proxy.scrollTo(selectedName, anchor: .center)
                    }
                }
        }
    }

    private var list: some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                // Names are unique within a folder and, unlike paths, need no building.
                ForEach(nodes, id: \.name) { node in
                    FileRowView(
                        node: node,
                        fraction: parentByteCount > 0
                            ? Double(node.byteCount) / Double(parentByteCount)
                            : 0,
                        color: colors[node.name],
                        isHighlighted: node.name == highlightedName,
                        isSelected: node.name == selectedName,
                        growth: growth(node),
                        isNew: isNew(node),
                        navigate: navigate,
                        quickLook: quickLook,
                        openInFinder: openInFinder,
                        moveToBin: moveToBin
                    )
                    .onHover { isHovering in
                        hover(node, isHovering)
                    }
                    Divider()
                        .padding(.leading, 52)
                }
            }
            // Rows that leave, to the Bin or to a filter, let the others close up.
            .motion(AppMotion.layout, value: nodes.count)
        }
        .background(.background)
    }
}

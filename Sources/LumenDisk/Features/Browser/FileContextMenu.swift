import SwiftUI

struct FileContextMenu: View {
    let node: FileNode
    let navigate: (FileNode) -> Void
    let quickLook: (FileNode) -> Void
    let openInFinder: (FileNode) -> Void
    let moveToBin: (FileNode) -> Void

    var body: some View {
        if node.canNavigate {
            Button("Open", systemImage: "arrow.right.circle", action: open)
        }
        Button("Quick Look", systemImage: "eye", action: preview)
        Button("Show in Finder", systemImage: "folder", action: showInFinder)
        Button("Copy Path", systemImage: "doc.on.doc", action: copyPath)

        Divider()

        Button("Move to Bin", systemImage: "trash", role: .destructive, action: moveItemToBin)
    }

    private func open() {
        navigate(node)
    }

    private func preview() {
        quickLook(node)
    }

    private func showInFinder() {
        openInFinder(node)
    }

    private func copyPath() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(node.path, forType: .string)
    }

    private func moveItemToBin() {
        moveToBin(node)
    }
}

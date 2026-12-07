import SwiftUI

struct SunburstDiskMapView: View {
    let title: String
    let root: FileNode
    let segments: [SunburstSegment]
    let typeShares: [FileTypeShare]
    @Binding var highlightedSegmentID: String?
    let navigate: (FileNode) -> Void
    let quickLook: (FileNode) -> Void
    let openInFinder: (FileNode) -> Void
    let moveToBin: (FileNode) -> Void

    /// The slice under the pointer, kept after the pointer leaves so the context menu,
    /// which ends hovering when it opens, still knows what was clicked.
    @State private var pointerSegment: SunburstSegment?
    @State private var transition: SunburstTransition?
    /// Each change of folder advances this by one; the canvas animates along it.
    @State private var phase = 0.0
    /// What the map showed before the latest change, to animate away from.
    @State private var shown: (rootID: String, segments: [SunburstSegment])?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Changes whenever the map has something different to draw.
    private struct Content: Equatable {
        let rootID: String
        let segmentCount: Int
        let byteCount: Int64
    }

    var body: some View {
        VStack(spacing: AppTheme.itemSpacing) {
            GeometryReader { proxy in
                let chartSize = min(proxy.size.width, proxy.size.height)

                ZStack {
                    SunburstCanvas(
                        segments: segments,
                        highlightedSegment: highlightedSegment,
                        transition: transition,
                        phase: phase
                    )
                        .accessibilityChildren {
                            ForEach(segments) { segment in
                                SunburstSegmentAccessibilityElement(
                                    segment: segment,
                                    navigate: navigate,
                                    openInFinder: openInFinder,
                                    moveToBin: moveToBin
                                )
                            }
                        }

                    centerDetail
                        .frame(width: chartSize * 0.5)
                        .allowsHitTesting(false)
                }
                .frame(width: chartSize, height: chartSize)
                .contentShape(.rect)
                .onContinuousHover { phase in
                    updateHover(phase, chartSize: chartSize)
                }
                .gesture(
                    SpatialTapGesture().onEnded { value in
                        open(segment(at: value.location, chartSize: chartSize))
                    }
                )
                .contextMenu {
                    if let node = pointerSegment?.node {
                        FileContextMenu(
                            node: node,
                            navigate: navigate,
                            quickLook: quickLook,
                            openInFinder: openInFinder,
                            moveToBin: moveToBin
                        )
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }

            if !typeShares.isEmpty {
                FileTypeBar(shares: typeShares)
                    .frame(maxWidth: 520)
                    .transition(.opacity)
            }

            Text("Inner ring: this folder’s contents. Outer rings: what is inside them. Click a folder to open it.")
                .font(.caption)
                .foregroundStyle(.tertiary)
                .multilineTextAlignment(.center)
        }
        .padding(AppTheme.sectionSpacing)
        .background(Color(nsColor: .controlBackgroundColor))
        .onChange(of: content, initial: true) { previous, current in
            animate(from: previous, to: current)
        }
    }

    private var content: Content {
        Content(rootID: root.id, segmentCount: segments.count, byteCount: root.byteCount)
    }

    private func animate(from previous: Content, to current: Content) {
        defer { shown = (current.rootID, segments) }
        // Filtering or removing an item redraws the same folder; only a change of
        // folder, or the first appearance, is worth a transition.
        guard shown == nil || previous.rootID != current.rootID, !reduceMotion else { return }

        transition = SunburstTransition.make(
            fromRootID: shown?.rootID,
            segments: shown?.segments ?? [],
            toRootID: current.rootID,
            segments: segments,
            startPhase: phase
        )
        withAnimation(.smooth(duration: 0.55)) {
            phase += 1
        }
    }

    private var highlightedSegment: SunburstSegment? {
        guard let highlightedSegmentID else { return nil }
        return segments.first { $0.id == highlightedSegmentID }
    }

    private var centerDetail: some View {
        let segment = highlightedSegment
        let node = segment.map(\.node) ?? root

        return VStack(spacing: AppTheme.compactSpacing) {
            Image(systemName: node?.systemImage ?? "square.stack.3d.up")
                .font(.title2)
                .foregroundStyle(.secondary)

            Text(segment?.title ?? title)
                .font(.headline)
                .lineLimit(2)
                .truncationMode(.middle)

            Text(segment?.byteCount ?? root.byteCount, format: .byteCount(style: .file))
                .font(.title2.weight(.semibold))
                .monospacedDigit()

            Text(detail(for: segment))
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(2)
        }
        .multilineTextAlignment(.center)
        .contentTransition(.opacity)
        .animation(reduceMotion ? nil : .smooth(duration: 0.3), value: root.id)
        .accessibilityHidden(true)
    }

    private func detail(for segment: SunburstSegment?) -> String {
        guard let segment else {
            return String(localized: "\(root.indexedFileCount.formatted()) files")
        }
        let share = segment.fraction.formatted(.percent.precision(.fractionLength(1)))
        guard let node = segment.node else {
            return String(localized: "\(share) of this folder")
        }
        if let dependencyKind = node.dependencyKind {
            return "\(share) · \(dependencyKind.title)"
        }
        return node.isDirectory
            ? String(localized: "\(share) · \(node.indexedFileCount.formatted()) files")
            : String(localized: "\(share) of this folder")
    }

    private func segment(at location: CGPoint, chartSize: Double) -> SunburstSegment? {
        SunburstHitTesting.segment(
            at: location,
            chartSize: CGSize(width: chartSize, height: chartSize),
            segments: segments
        )
    }

    private func updateHover(_ phase: HoverPhase, chartSize: Double) {
        switch phase {
        case let .active(location):
            let hovered = segment(at: location, chartSize: chartSize)
            if pointerSegment?.id != hovered?.id {
                pointerSegment = hovered
            }
            if highlightedSegmentID != hovered?.id {
                highlightedSegmentID = hovered?.id
            }
        case .ended:
            highlightedSegmentID = nil
        }
    }

    private func open(_ segment: SunburstSegment?) {
        guard let node = segment?.node, node.canNavigate else { return }
        highlightedSegmentID = nil
        navigate(node)
    }
}

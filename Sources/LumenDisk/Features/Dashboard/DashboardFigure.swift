import Foundation

/// A named number of the overview.
struct DashboardFigure: Identifiable {
    let label: String
    let value: String
    /// Used in place of the label where the column is too narrow for it.
    var shortLabel: String?
    /// The part of the disk's bar the figure measures, if it is one.
    var swatch: DashboardSwatch.Kind?
    var help: String?

    var id: String {
        label
    }
}

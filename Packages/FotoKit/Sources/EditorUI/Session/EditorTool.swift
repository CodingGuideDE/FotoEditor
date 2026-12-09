import EditModel
import Foundation

/// The tabs of the tool bar (PRODUCT_SPEC.md §5), in display order.
public enum EditorTool: String, CaseIterable, Identifiable, Sendable {
    case presets
    case crop
    case light
    case color
    case hsl
    case colorGrading
    case curves
    case detail
    case effects
    case masks

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .presets: String(localized: "Presets", bundle: .module)
        case .crop: String(localized: "Crop", bundle: .module)
        case .light: String(localized: "Light", bundle: .module)
        case .color: String(localized: "Color", bundle: .module)
        case .hsl: String(localized: "HSL", bundle: .module)
        case .colorGrading: String(localized: "Color Grading", bundle: .module)
        case .curves: String(localized: "Curves", bundle: .module)
        case .detail: String(localized: "Detail", bundle: .module)
        case .effects: String(localized: "Effects", bundle: .module)
        case .masks: String(localized: "Masks", bundle: .module)
        }
    }

    public var systemImage: String {
        switch self {
        case .presets: "camera.filters"
        case .crop: "crop.rotate"
        case .light: "sun.max"
        case .color: "drop"
        case .hsl: "paintpalette"
        case .colorGrading: "circle.lefthalf.filled"
        case .curves: "chart.xyaxis.line"
        case .detail: "circle.dotted"
        case .effects: "sparkles"
        case .masks: "circle.dashed.inset.filled"
        }
    }

    /// Single-key shortcut (DESIGN_GUIDELINES.md §6).
    public var shortcut: Character {
        switch self {
        case .presets: "1"
        case .crop: "2"
        case .light: "3"
        case .color: "4"
        case .hsl: "5"
        case .colorGrading: "6"
        case .curves: "7"
        case .detail: "8"
        case .effects: "9"
        case .masks: "m"
        }
    }

    /// The recipe group edited by this tool (drives the "modified" dot and reset), if any.
    var adjustmentGroup: AdjustmentGroup? {
        switch self {
        case .crop: .geometry
        case .light: .light
        case .color: .color
        case .hsl: .hsl
        case .colorGrading: .colorGrading
        case .curves: .curves
        case .detail: .detail
        case .effects: .effects
        default: nil
        }
    }

    /// Milestone in docs/ROADMAP.md that delivers this tool.
    var plannedMilestone: String? {
        switch self {
        case .presets, .crop, .light, .color, .hsl, .colorGrading, .curves, .masks, .detail, .effects: nil
        }
    }
}

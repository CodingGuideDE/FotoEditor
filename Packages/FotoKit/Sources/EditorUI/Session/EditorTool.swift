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

    /// One sentence on what the tool is for: the accessibility hint of its tab (VoiceOver). Not shown
    /// in the inspector (user decision 2026-12-12).
    public var summary: String {
        switch self {
        case .presets: String(localized: "Give the photo a ready-made look with one click.", bundle: .module)
        case .crop: String(localized: "Crop, straighten and rotate the photo.", bundle: .module)
        case .light: String(localized: "Brightness, contrast, highlights and shadows.", bundle: .module)
        case .color: String(localized: "White balance, vibrance and saturation.", bundle: .module)
        case .hsl: String(localized: "Change single colors, e.g. make the sky bluer.", bundle: .module)
        case .colorGrading:
            String(localized: "Tint shadows, midtones and highlights for a mood.", bundle: .module)
        case .curves: String(localized: "Fine-tune brightness and contrast with a curve.", bundle: .module)
        case .detail: String(localized: "Sharpen the photo and reduce noise.", bundle: .module)
        case .effects: String(localized: "Vignette and film grain.", bundle: .module)
        case .masks:
            String(localized: "Edit only part of the photo, e.g. the sky or a person.", bundle: .module)
        }
    }

    /// The panel is mostly sliders, so the inspector explains how to use them.
    var usesSliders: Bool {
        switch self {
        case .light, .color, .hsl, .colorGrading, .detail, .effects: true
        case .presets, .crop, .curves, .masks: false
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

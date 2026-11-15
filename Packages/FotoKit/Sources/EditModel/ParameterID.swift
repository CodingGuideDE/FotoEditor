import Foundation

/// Groups of adjustments. Each group maps to one block in `EditRecipe` and
/// usually to one tool panel in the editor.
public enum AdjustmentGroup: String, CaseIterable, Codable, Sendable {
    case light
    case color
}

/// Stable identifier for every user-facing scalar parameter.
///
/// Raw values are persisted (presets, recipes) and must never change.
public enum ParameterID: String, CaseIterable, Codable, Sendable {
    // Light
    case exposure
    case contrast
    case highlights
    case shadows
    case whites
    case blacks

    // Color
    case temperature
    case tint
    case vibrance
    case saturation

    public var group: AdjustmentGroup {
        switch self {
        case .exposure, .contrast, .highlights, .shadows, .whites, .blacks: .light
        case .temperature, .tint, .vibrance, .saturation: .color
        }
    }
}

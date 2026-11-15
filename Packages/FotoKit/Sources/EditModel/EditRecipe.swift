import Foundation

/// Complete, non-destructive description of an edit. All values are UI values;
/// conversion to engine values happens exclusively in `ParameterMapping`.
///
/// `EditRecipe()` is the neutral (unedited) state. Any change to the stored
/// properties requires bumping `currentSchemaVersion` and adding a migration
/// in `RecipeCoder`.
public struct EditRecipe: Codable, Sendable, Hashable {
    public static let currentSchemaVersion = 1

    public var schemaVersion: Int = EditRecipe.currentSchemaVersion
    public var light = LightAdjustments()
    public var color = ColorAdjustments()

    public init() {}

    public var isNeutral: Bool {
        light.isNeutral && color.isNeutral
    }

    public func isNeutral(_ group: AdjustmentGroup) -> Bool {
        switch group {
        case .light: light.isNeutral
        case .color: color.isNeutral
        }
    }

    public mutating func reset(_ group: AdjustmentGroup) {
        switch group {
        case .light: light = LightAdjustments()
        case .color: color = ColorAdjustments()
        }
    }

    /// Uniform access to scalar parameters, used by generated tool panels.
    /// Setting clamps the value to the descriptor's range.
    public subscript(parameter: ParameterID) -> Double {
        get { self[keyPath: Self.keyPath(for: parameter)] }
        set {
            let clamped = ParameterDescriptor.descriptor(for: parameter).clamped(newValue)
            self[keyPath: Self.keyPath(for: parameter)] = clamped
        }
    }

    private static func keyPath(for parameter: ParameterID) -> WritableKeyPath<EditRecipe, Double> {
        switch parameter {
        case .exposure: \.light.exposure
        case .contrast: \.light.contrast
        case .highlights: \.light.highlights
        case .shadows: \.light.shadows
        case .whites: \.light.whites
        case .blacks: \.light.blacks
        case .temperature: \.color.temperature
        case .tint: \.color.tint
        case .vibrance: \.color.vibrance
        case .saturation: \.color.saturation
        }
    }
}

public struct LightAdjustments: Codable, Sendable, Hashable {
    /// Exposure in EV, −5…+5.
    public var exposure: Double = 0
    public var contrast: Double = 0
    public var highlights: Double = 0
    public var shadows: Double = 0
    public var whites: Double = 0
    public var blacks: Double = 0

    public init() {}

    public var isNeutral: Bool { self == LightAdjustments() }
}

public struct ColorAdjustments: Codable, Sendable, Hashable {
    public var temperature: Double = 0
    public var tint: Double = 0
    public var vibrance: Double = 0
    public var saturation: Double = 0

    public init() {}

    public var isNeutral: Bool { self == ColorAdjustments() }
    public var isWhiteBalanceNeutral: Bool { temperature == 0 && tint == 0 }
}

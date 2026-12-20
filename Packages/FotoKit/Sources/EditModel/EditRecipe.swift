import Foundation

/// Complete, non-destructive description of an edit. All values are UI values;
/// conversion to engine values happens exclusively in `ParameterMapping`.
///
/// `EditRecipe()` is the neutral (unedited) state. Any change to the stored
/// properties requires bumping `currentSchemaVersion` and adding a migration
/// in `RecipeCoder`.
public struct EditRecipe: Codable, Sendable, Hashable {
    /// Version history: 1 = light + color; 2 = geometry (crop, M3); 3 = HSL + color grading;
    /// 4 = HSL color ranges picked with the pipette; 5 = masks (local adjustments);
    /// 6 = lasso masks (new mask component kind); 7 = curves; 8 = straighten (`geometry.straighten`);
    /// 9 = applied preset (`look`); 10 = sharpening, noise reduction and vignette (`detail`, `effects`);
    /// 11 = subject, person and background masks (new mask component kind `subject`);
    /// 12 = object masks picked by clicks (new mask component kind `object`);
    /// 13 = more colors in masks (`vibrance`, `colorHue`, `colorAmount` in mask adjustments);
    /// 14 = feather of object masks (`ObjectMask.feather`);
    /// 15 = grain and fade (`effects`), per-channel base curves of the applied preset (`look.baseCurves`);
    /// 16 = masks hold every adjustment group except geometry (`LocalAdjustments` groups);
    /// 17 = quarter turns, flips and perspective (`geometry`);
    /// 18 = HSL variance per band and picked color range (`HSLBandValues.variance`).
    public static let currentSchemaVersion = 18

    public var schemaVersion: Int = EditRecipe.currentSchemaVersion
    /// Added in schema 2.
    public var geometry = GeometryAdjustments()
    public var light = LightAdjustments()
    public var color = ColorAdjustments()
    public var hsl = HSLAdjustments()
    public var colorGrading = ColorGrading()
    /// Local adjustments, applied in order (stage 10 of the pipeline).
    public var masks: [LocalAdjustmentMask] = []
    /// Tone and color curves (stage 7). Added in schema 7.
    public var curves = CurveAdjustments()
    /// The applied preset and its intensity (EditRecipe+Presets). Its values are already part of
    /// the groups above; this only remembers where they came from. Added in schema 9.
    public var look: LookReference?
    /// Sharpening and noise reduction (stage 11). Added in schema 10.
    public var detail = DetailAdjustments()
    /// Vignette (stage 12). Added in schema 10; grain and fade in schema 15.
    public var effects = EffectsAdjustments()

    public init() {}

    /// A recipe with masks is not neutral even if the masks have no adjustments yet:
    /// the user has started drawing them, and they must be saved.
    public var isNeutral: Bool {
        AdjustmentGroup.allCases.allSatisfy(isNeutral) && masks.isEmpty
    }

    public func isNeutral(_ group: AdjustmentGroup) -> Bool {
        switch group {
        case .geometry: geometry.isNeutral
        case .light: light.isNeutral
        case .color: color.isNeutral
        case .hsl: hsl.isNeutral
        case .colorGrading: colorGrading.isNeutral
        case .curves: curves.isNeutral
        case .detail: detail.isNeutral
        case .effects: effects.isNeutral
        }
    }

    public mutating func reset(_ group: AdjustmentGroup) {
        switch group {
        case .geometry: geometry = GeometryAdjustments()
        case .light: light = LightAdjustments()
        case .color: color = ColorAdjustments()
        case .hsl: hsl = HSLAdjustments()
        case .colorGrading: colorGrading = ColorGrading()
        case .curves: curves = CurveAdjustments()
        case .detail: detail = DetailAdjustments()
        case .effects: effects = EffectsAdjustments()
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
        case .gradingBalance: \.colorGrading.balance
        case .gradingBlending: \.colorGrading.blending
        case .sharpenAmount: \.detail.sharpenAmount
        case .sharpenRadius: \.detail.sharpenRadius
        case .sharpenMasking: \.detail.sharpenMasking
        case .noiseReductionLuminance: \.detail.noiseReductionLuminance
        case .noiseReductionColor: \.detail.noiseReductionColor
        case .vignetteAmount: \.effects.vignetteAmount
        case .vignetteMidpoint: \.effects.vignetteMidpoint
        case .vignetteFeather: \.effects.vignetteFeather
        case .vignetteRoundness: \.effects.vignetteRoundness
        case .grainAmount: \.effects.grainAmount
        case .grainSize: \.effects.grainSize
        case .grainRoughness: \.effects.grainRoughness
        case .fade: \.effects.fade
        default:
            if let target = parameter.hslTarget {
                switch target.component {
                case .hue: \.hsl[target.band].hue
                case .saturation: \.hsl[target.band].saturation
                case .luminance: \.hsl[target.band].luminance
                case .variance: \.hsl[target.band].variance
                }
            } else if let target = parameter.wheelTarget {
                switch target.component {
                case .hue: \.colorGrading[target.wheel].hue
                case .saturation: \.colorGrading[target.wheel].saturation
                case .luminance: \.colorGrading[target.wheel].luminance
                case .variance: preconditionFailure("Color wheels have no variance")
                }
            } else {
                preconditionFailure("No storage for parameter \(parameter)")
            }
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

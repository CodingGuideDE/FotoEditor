import Foundation

/// Groups of adjustments. Each group maps to one block in `EditRecipe` and
/// usually to one tool panel in the editor.
public enum AdjustmentGroup: String, CaseIterable, Codable, Sendable {
    /// Crop (later also straighten, rotate, flip, perspective). Has no scalar sliders.
    case geometry
    case light
    case color
    case hsl
    case colorGrading
    /// Tone and hue curves. Has no scalar sliders.
    case curves
    /// Sharpening and noise reduction (stage 11). Added in schema 10.
    case detail
    /// Vignette (stage 12). Added in schema 10.
    case effects
}

/// Hue, saturation or luminance of an HSL band or a color wheel; variance only for HSL bands.
public enum ColorComponent: String, CaseIterable, Codable, Sendable {
    case hue
    case saturation
    case luminance
    /// Color contrast within the band (HSL only, schema v18).
    case variance

    /// The components a color wheel has (no variance).
    public static let wheelComponents: [ColorComponent] = [.hue, .saturation, .luminance]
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

    // HSL: band × component
    case hslRedHue, hslRedSaturation, hslRedLuminance
    case hslOrangeHue, hslOrangeSaturation, hslOrangeLuminance
    case hslYellowHue, hslYellowSaturation, hslYellowLuminance
    case hslGreenHue, hslGreenSaturation, hslGreenLuminance
    case hslAquaHue, hslAquaSaturation, hslAquaLuminance
    case hslBlueHue, hslBlueSaturation, hslBlueLuminance
    case hslPurpleHue, hslPurpleSaturation, hslPurpleLuminance
    case hslMagentaHue, hslMagentaSaturation, hslMagentaLuminance
    // HSL variance per band (schema v18): color contrast within the band.
    case hslRedVariance, hslOrangeVariance, hslYellowVariance, hslGreenVariance
    case hslAquaVariance, hslBlueVariance, hslPurpleVariance, hslMagentaVariance

    // Color Grading: wheel × component, then balance and blending
    case gradingShadowsHue, gradingShadowsSaturation, gradingShadowsLuminance
    case gradingMidtonesHue, gradingMidtonesSaturation, gradingMidtonesLuminance
    case gradingHighlightsHue, gradingHighlightsSaturation, gradingHighlightsLuminance
    case gradingGlobalHue, gradingGlobalSaturation, gradingGlobalLuminance
    case gradingBalance
    case gradingBlending

    // Detail
    case sharpenAmount
    case sharpenRadius
    case sharpenMasking
    case noiseReductionLuminance
    case noiseReductionColor

    // Effects
    case vignetteAmount
    case vignetteMidpoint
    case vignetteFeather
    case vignetteRoundness
    case grainAmount
    case grainSize
    case grainRoughness
    case fade

    public var group: AdjustmentGroup {
        switch self {
        case .exposure, .contrast, .highlights, .shadows, .whites, .blacks: .light
        case .temperature, .tint, .vibrance, .saturation: .color
        case .sharpenAmount, .sharpenRadius, .sharpenMasking, .noiseReductionLuminance, .noiseReductionColor: .detail
        case .vignetteAmount, .vignetteMidpoint, .vignetteFeather, .vignetteRoundness, .grainAmount, .grainSize,
            .grainRoughness, .fade:
            .effects
        default: hslTarget != nil ? .hsl : .colorGrading
        }
    }

    /// Band and component for HSL parameters, `nil` otherwise.
    public var hslTarget: (band: HSLBand, component: ColorComponent)? {
        Self.hslTargets[self]
    }

    /// Wheel and component for color wheel parameters, `nil` otherwise
    /// (also for `gradingBalance` and `gradingBlending`).
    public var wheelTarget: (wheel: ColorWheelID, component: ColorComponent)? {
        Self.wheelTargets[self]
    }

    /// The HSL parameter for `component` of `band`.
    public static func hsl(_ band: HSLBand, _ component: ColorComponent) -> ParameterID {
        hslParameters[HSLKey(band: band, component: component)]!
    }

    /// The color grading parameter for `component` of `wheel`.
    public static func grading(_ wheel: ColorWheelID, _ component: ColorComponent) -> ParameterID {
        wheelParameters[WheelKey(wheel: wheel, component: component)]!
    }

    // MARK: Lookup tables (derived from the raw values, so cases and targets cannot drift apart)

    private struct HSLKey: Hashable {
        let band: HSLBand
        let component: ColorComponent
    }

    private struct WheelKey: Hashable {
        let wheel: ColorWheelID
        let component: ColorComponent
    }

    private static let hslTargets: [ParameterID: (band: HSLBand, component: ColorComponent)] = {
        var result: [ParameterID: (band: HSLBand, component: ColorComponent)] = [:]
        for band in HSLBand.allCases {
            for component in ColorComponent.allCases {
                let raw = "hsl" + band.rawValue.capitalized + component.rawValue.capitalized
                if let parameter = ParameterID(rawValue: raw) { result[parameter] = (band, component) }
            }
        }
        return result
    }()

    private static let wheelTargets: [ParameterID: (wheel: ColorWheelID, component: ColorComponent)] = {
        var result: [ParameterID: (wheel: ColorWheelID, component: ColorComponent)] = [:]
        for wheel in ColorWheelID.allCases {
            for component in ColorComponent.allCases {
                let raw = "grading" + wheel.rawValue.capitalized + component.rawValue.capitalized
                if let parameter = ParameterID(rawValue: raw) { result[parameter] = (wheel, component) }
            }
        }
        return result
    }()

    private static let hslParameters: [HSLKey: ParameterID] = Dictionary(
        uniqueKeysWithValues: hslTargets.map { (HSLKey(band: $1.band, component: $1.component), $0) })

    private static let wheelParameters: [WheelKey: ParameterID] = Dictionary(
        uniqueKeysWithValues: wheelTargets.map { (WheelKey(wheel: $1.wheel, component: $1.component), $0) })
}

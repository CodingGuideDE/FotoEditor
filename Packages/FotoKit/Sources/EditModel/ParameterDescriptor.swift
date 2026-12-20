import Foundation

/// Metadata for a user-facing parameter: range, step, neutral value, title and
/// value formatting. Tool panels are generated from these descriptors.
public struct ParameterDescriptor: Sendable, Identifiable, Hashable {
    public enum ValueFormat: Sendable, Hashable {
        /// Whole numbers with explicit sign, e.g. "+12".
        case signedInteger
        /// Exposure values with two decimals and explicit sign, e.g. "+0.35".
        case exposureValue
        /// Whole numbers without sign, e.g. "35".
        case unsignedInteger
        /// Angle in whole degrees, e.g. "210°".
        case degrees
        /// One decimal without sign, e.g. "1.5" (sharpening radius).
        case decimal
    }

    public let id: ParameterID
    public let range: ClosedRange<Double>
    public let step: Double
    public let neutral: Double
    public let format: ValueFormat

    public var group: AdjustmentGroup { id.group }

    /// `true` when the neutral value sits inside the range (slider fills from the
    /// middle), `false` when it sits at the lower bound (slider fills from the left).
    public var isBipolar: Bool { neutral > range.lowerBound }

    public func clamped(_ value: Double) -> Double {
        min(max(value, range.lowerBound), range.upperBound)
    }

    /// Localized display name.
    public var title: String {
        switch id {
        case .exposure: String(localized: "Exposure", bundle: .module)
        case .contrast: String(localized: "Contrast", bundle: .module)
        case .highlights: String(localized: "Highlights", bundle: .module)
        case .shadows: String(localized: "Shadows", bundle: .module)
        case .whites: String(localized: "Whites", bundle: .module)
        case .blacks: String(localized: "Blacks", bundle: .module)
        case .temperature: String(localized: "Temperature", bundle: .module)
        case .tint: String(localized: "Tint", bundle: .module)
        case .vibrance: String(localized: "Vibrance", bundle: .module)
        case .saturation: String(localized: "Saturation", bundle: .module)
        case .gradingBalance: String(localized: "Balance", bundle: .module)
        case .gradingBlending: String(localized: "Blending", bundle: .module)
        case .sharpenAmount, .vignetteAmount, .grainAmount, .fade: String(localized: "Amount", bundle: .module)
        case .sharpenRadius: String(localized: "Radius", bundle: .module)
        case .sharpenMasking: String(localized: "Masking", bundle: .module)
        case .noiseReductionLuminance: String(localized: "Luminance", bundle: .module)
        case .noiseReductionColor: String(localized: "Color", bundle: .module)
        case .vignetteMidpoint: String(localized: "Midpoint", bundle: .module)
        case .vignetteFeather: String(localized: "Feather", bundle: .module)
        case .vignetteRoundness: String(localized: "Roundness", bundle: .module)
        case .grainSize: String(localized: "Size", bundle: .module)
        case .grainRoughness: String(localized: "Roughness", bundle: .module)
        default:
            switch (id.hslTarget?.component ?? id.wheelTarget?.component) {
            case .hue: String(localized: "Hue", bundle: .module)
            case .saturation: String(localized: "Saturation", bundle: .module)
            case .luminance, nil: String(localized: "Luminance", bundle: .module)
            case .variance: String(localized: "Variance", bundle: .module)
            }
        }
    }

    /// Locale-aware formatted value for display next to the slider.
    public func formatted(_ value: Double) -> String {
        Self.format(value, as: format)
    }

    /// Formats a value like a parameter with `format`, for values that are not a `ParameterID`
    /// (e.g. the sliders of a picked HSL color range).
    public static func format(_ value: Double, as format: ValueFormat) -> String {
        switch format {
        case .signedInteger:
            value.rounded().formatted(
                .number.precision(.fractionLength(0)).sign(strategy: .always(includingZero: false)))
        case .exposureValue:
            value.formatted(.number.precision(.fractionLength(2)).sign(strategy: .always(includingZero: false)))
        case .unsignedInteger:
            value.rounded().formatted(.number.precision(.fractionLength(0)))
        case .degrees:
            value.rounded().formatted(.number.precision(.fractionLength(0))) + "°"
        case .decimal:
            value.formatted(.number.precision(.fractionLength(1)))
        }
    }
}

extension ParameterDescriptor {
    private static func standard(_ id: ParameterID) -> ParameterDescriptor {
        ParameterDescriptor(id: id, range: -100...100, step: 1, neutral: 0, format: .signedInteger)
    }

    /// Descriptor for every parameter. Ranges follow docs/PRODUCT_SPEC.md §6.
    public static func descriptor(for id: ParameterID) -> ParameterDescriptor {
        switch id {
        case .exposure:
            ParameterDescriptor(id: id, range: -5...5, step: 0.01, neutral: 0, format: .exposureValue)
        case .contrast, .highlights, .shadows, .whites, .blacks, .vibrance, .saturation:
            standard(id)
        case .temperature, .tint:
            // SPEC: M0 uses a relative −100…+100 scale for all formats; Kelvin for RAW follows in M1.
            standard(id)
        case .gradingBalance:
            standard(id)
        case .gradingBlending:
            ParameterDescriptor(
                id: id, range: 0...100, step: 1, neutral: ColorGrading.neutralBlending, format: .unsignedInteger)
        case .sharpenAmount:
            ParameterDescriptor(id: id, range: 0...150, step: 1, neutral: 0, format: .unsignedInteger)
        case .sharpenRadius:
            ParameterDescriptor(
                id: id, range: 0.5...3, step: 0.1, neutral: DetailAdjustments().sharpenRadius, format: .decimal)
        case .sharpenMasking, .noiseReductionLuminance, .noiseReductionColor:
            ParameterDescriptor(id: id, range: 0...100, step: 1, neutral: 0, format: .unsignedInteger)
        case .vignetteAmount, .vignetteRoundness:
            standard(id)
        case .vignetteMidpoint:
            ParameterDescriptor(
                id: id, range: 0...100, step: 1, neutral: EffectsAdjustments().vignetteMidpoint,
                format: .unsignedInteger)
        case .vignetteFeather:
            ParameterDescriptor(
                id: id, range: 0...100, step: 1, neutral: EffectsAdjustments().vignetteFeather, format: .unsignedInteger
            )
        case .grainAmount, .fade:
            ParameterDescriptor(id: id, range: 0...100, step: 1, neutral: 0, format: .unsignedInteger)
        case .grainSize:
            ParameterDescriptor(
                id: id, range: 0...100, step: 1, neutral: EffectsAdjustments().grainSize, format: .unsignedInteger)
        case .grainRoughness:
            ParameterDescriptor(
                id: id, range: 0...100, step: 1, neutral: EffectsAdjustments().grainRoughness, format: .unsignedInteger)
        default:
            if let target = id.wheelTarget {
                switch target.component {
                case .hue: ParameterDescriptor(id: id, range: 0...360, step: 1, neutral: 0, format: .degrees)
                case .saturation:
                    ParameterDescriptor(id: id, range: 0...100, step: 1, neutral: 0, format: .unsignedInteger)
                case .luminance, .variance: standard(id)
                }
            } else {
                // HSL hue, saturation and luminance per band.
                standard(id)
            }
        }
    }

    /// Parameters of a group in display order (coarse to fine).
    public static func parameters(in group: AdjustmentGroup) -> [ParameterDescriptor] {
        ParameterID.allCases.filter { $0.group == group }.map(descriptor(for:))
    }
}

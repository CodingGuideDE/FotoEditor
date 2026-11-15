import Foundation

/// Metadata for a user-facing parameter: range, step, neutral value, title and
/// value formatting. Tool panels are generated from these descriptors.
public struct ParameterDescriptor: Sendable, Identifiable, Hashable {
    public enum ValueFormat: Sendable, Hashable {
        /// Whole numbers with explicit sign, e.g. "+12".
        case signedInteger
        /// Exposure values with two decimals and explicit sign, e.g. "+0.35".
        case exposureValue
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
        }
    }

    /// Locale-aware formatted value for display next to the slider.
    public func formatted(_ value: Double) -> String {
        switch format {
        case .signedInteger:
            value.rounded().formatted(.number.precision(.fractionLength(0)).sign(strategy: .always(includingZero: false)))
        case .exposureValue:
            value.formatted(.number.precision(.fractionLength(2)).sign(strategy: .always(includingZero: false)))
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
        }
    }

    /// Parameters of a group in display order (coarse to fine).
    public static func parameters(in group: AdjustmentGroup) -> [ParameterDescriptor] {
        ParameterID.allCases.filter { $0.group == group }.map(descriptor(for:))
    }
}

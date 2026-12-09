import Foundation

/// White balance presets of the Color panel (PRODUCT_SPEC.md §5 "Weißabgleich … Pipette, Presets").
public enum WhiteBalancePreset: String, CaseIterable, Sendable {
    /// The camera's white balance: temperature and tint 0.
    case asShot
    /// Estimated from the photo (`WhiteBalanceSolver` in RenderEngine).
    case auto
    case daylight
    case cloudy
    case shade
    case tungsten
    case fluorescent
    case flash

    /// Colour temperature of the light source, `nil` for `asShot` and `auto`.
    ///
    /// Light-source presets need the camera's as-shot temperature to be translated into the
    /// relative temperature scale, so they are only offered for RAW files.
    public var kelvin: Double? {
        switch self {
        case .asShot, .auto: nil
        case .daylight: 5500
        case .cloudy: 6500
        case .shade: 7500
        case .tungsten: 2850
        case .fluorescent: 3800
        case .flash: 5500
        }
    }

    /// Presets that make sense for a photo; light sources only with a known as-shot temperature.
    public static func available(asShotTemperature: Double?) -> [WhiteBalancePreset] {
        asShotTemperature == nil ? [.asShot, .auto] : allCases
    }
}

extension ParameterMapping {
    /// White balance in Kelvin for RAW files. The recipe keeps the relative −100…+100 scale for
    /// all formats; for RAW the slider shows and the presets set Kelvin relative to the camera's
    /// as-shot temperature. One octave per 100 units, the same factor the render stage uses
    /// (`whiteBalance(_:)`), so the shown Kelvin and the rendered result agree.
    // SPEC: PRODUCT_SPEC.md §6 asks for 2000…50000 K on RAW. With the relative scale the reachable
    // range is as-shot ÷ 2 … × 2 (e.g. 2500…10000 K at 5000 K as shot), which covers every light
    // source preset. A true Kelvin range needs white balance inside CIRAWFilter (schema change).
    public enum Kelvin {
        /// Kelvin shown for a relative temperature value.
        public static func kelvin(forTemperature temperature: Double, asShot: Double) -> Double {
            asShot * pow(2, temperature / 100)
        }

        /// Relative temperature value for `kelvin`, clamped to the parameter's range.
        public static func temperature(forKelvin kelvin: Double, asShot: Double) -> Double {
            guard kelvin > 0, asShot > 0 else { return 0 }
            let value = 100 * log2(kelvin / asShot)
            return ParameterDescriptor.descriptor(for: .temperature).clamped(value)
        }

        /// Kelvin rounded to 50 K, as shown on the slider ("5450 K").
        public static func display(_ kelvin: Double) -> Double {
            (kelvin / 50).rounded() * 50
        }
    }
}

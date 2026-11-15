import Foundation

/// The single place where UI values become engine values.
/// Render stages consume these structs and never interpret UI values themselves.
public enum ParameterMapping {
    /// Inputs for the tone kernel. All values except `exposureEV` are −1…+1.
    public struct Tone: Sendable, Hashable {
        public var exposureEV: Double
        public var contrast: Double
        public var highlights: Double
        public var shadows: Double
        public var whites: Double
        public var blacks: Double

        public init(exposureEV: Double, contrast: Double, highlights: Double, shadows: Double, whites: Double, blacks: Double) {
            self.exposureEV = exposureEV
            self.contrast = contrast
            self.highlights = highlights
            self.shadows = shadows
            self.whites = whites
            self.blacks = blacks
        }
    }

    /// Inputs for `CITemperatureAndTint`: the source neutral (temperature, tint)
    /// is mapped to `targetNeutral`.
    public struct WhiteBalance: Sendable, Hashable {
        public static let referenceTemperature = 6500.0
        public var targetTemperature: Double
        public var targetTint: Double
    }

    public struct Color: Sendable, Hashable {
        /// `CIVibrance.amount`, −1…+1.
        public var vibranceAmount: Double
        /// `CIColorControls.saturation`, 0…2 (1 = neutral).
        public var saturation: Double
    }

    public static func tone(_ light: LightAdjustments) -> Tone {
        Tone(
            exposureEV: light.exposure,
            contrast: light.contrast / 100,
            highlights: light.highlights / 100,
            shadows: light.shadows / 100,
            whites: light.whites / 100,
            blacks: light.blacks / 100
        )
    }

    public static func whiteBalance(_ color: ColorAdjustments) -> WhiteBalance {
        // CITemperatureAndTint maps the source neutral onto the target neutral. A target that
        // is *lower* than the reference makes the image warmer, so the UI value is inverted.
        // One octave (factor 2) at ±100 gives roughly 3250 K…13000 K, similar to other editors.
        let factor = pow(2.0, -color.temperature / 100)
        return WhiteBalance(
            targetTemperature: WhiteBalance.referenceTemperature * factor,
            targetTint: -color.tint
        )
    }

    public static func color(_ color: ColorAdjustments) -> Color {
        Color(vibranceAmount: color.vibrance / 100, saturation: 1 + color.saturation / 100)
    }
}

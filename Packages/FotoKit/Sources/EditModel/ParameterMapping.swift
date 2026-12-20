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

        public init(
            exposureEV: Double, contrast: Double, highlights: Double, shadows: Double, whites: Double, blacks: Double
        ) {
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
        /// Vibrance strength for the color kernel, −1…+1 (0 = neutral).
        public var vibranceAmount: Double
        /// Chroma scale for the color kernel, 0…2 (0 = greyscale, 1 = neutral).
        public var saturation: Double
    }

    /// Inputs for the HSL kernel. Arrays have one entry per `HSLBand`, in `allCases` order.
    public struct HSL: Sendable, Hashable {
        /// Largest hue rotation at ±100, in radians (30°): enough to turn red into orange or magenta.
        public static let maximumHueShift = Double.pi / 6

        /// Hue rotation in radians.
        public var hueShift: [Double]
        /// Relative chroma change, −1 (grey) … +1 (double).
        public var saturation: [Double]
        /// Relative lightness change, −1…+1.
        public var luminance: [Double]
        /// Color contrast within the band, −1 (uniform) … +1 (twice the local differences).
        public var variance: [Double] = Array(repeating: 0, count: 8)
        /// Picked color ranges, at most `HSLAdjustments.maximumColorRanges`.
        public var colorRanges: [ColorRange] = []

        /// No hue, saturation or luminance change (variance runs in its own kernel).
        public var isNeutral: Bool {
            (hueShift + saturation + luminance).allSatisfy { $0 == 0 } && colorRanges.allSatisfy(\.isNeutral)
        }

        /// Whether any band or picked color range changes the variance.
        public var hasVariance: Bool {
            variance.contains { $0 != 0 } || colorRanges.contains { $0.variance != 0 }
        }

        /// Radius of the neighbourhood the variance compares a pixel with, relative to the long
        /// edge of the image: the same on the preview, thumbnails and the export.
        public static let varianceRadius = 0.008

        /// A soft ellipsoid in OKLCh around a picked color. The kernel weights a pixel by its
        /// normalized distance d = |(Δhue / hueWidth, Δchroma / chromaWidth, Δlightness / lightnessWidth)|:
        /// full effect at d = 0, fading smoothly to nothing at d = 1.
        public struct ColorRange: Sendable, Hashable {
            /// Half-widths at range 50; range 0 and 100 scale them by ¼ and 4.
            public static let baseHueWidth = 0.45  // radians, ≈ 26°
            public static let baseLightnessWidth = 0.3
            /// Chroma half-width relative to the picked chroma, with a lower limit for weak colors.
            public static let baseRelativeChromaWidth = 0.6
            public static let minimumChromaWidth = 0.04
            /// Below this chroma the picked color counts as grey: its hue is meaningless, so the
            /// region is defined by chroma and lightness only.
            public static let greyChroma = 0.02

            /// Picked color in OKLCh.
            public var lightness: Double
            public var chroma: Double
            /// Hue angle in radians, 0…2π.
            public var hue: Double
            /// Half-width in hue (radians); 0 means "ignore hue" (grey picked).
            public var hueWidth: Double
            public var chromaWidth: Double
            public var lightnessWidth: Double
            /// Same units as the band arrays.
            public var hueShift: Double
            public var saturation: Double
            public var luminance: Double
            public var variance: Double = 0

            /// No hue, saturation or luminance change (variance runs in its own kernel).
            public var isNeutral: Bool { hueShift == 0 && saturation == 0 && luminance == 0 }
        }
    }

    /// Inputs for the color grading kernel, in OKLab.
    public struct Grading: Sendable, Hashable {
        /// Largest color offset (OKLab chroma at lightness 1) at wheel saturation 100. The kernel
        /// scales it by √L, so middle grey reaches ≈ 0.19 and a deep shadow (L 0.3) ≈ 0.14: a
        /// strong cast at the rim of the wheel, comparable to the wheels in DaVinci Resolve.
        public static let maximumChroma = 0.25
        /// OKLab lightness of middle grey (0.18 linear): the default split between the ranges.
        public static let middleGreyLightness = cbrt(0.18)

        public struct Wheel: Sendable, Hashable {
            /// OKLab (a, b) offset, scaled by pixel lightness in the kernel.
            public var a: Double
            public var b: Double
            /// Relative lightness change, −1…+1.
            public var lightness: Double
        }

        public var shadows: Wheel
        public var midtones: Wheel
        public var highlights: Wheel
        public var global: Wheel
        /// OKLab lightness where shadows end and highlights begin (centres of the transitions).
        public var shadowEdge: Double
        public var highlightEdge: Double
        /// Half-width of the soft transitions between the ranges.
        public var transitionWidth: Double
        /// `false` when no wheel changes anything; the stage is skipped.
        public var hasEffect: Bool
    }

    public static func hsl(_ hsl: HSLAdjustments) -> HSL {
        let bands = HSLBand.allCases.map { hsl[$0] }
        return HSL(
            hueShift: bands.map { $0.hue / 100 * HSL.maximumHueShift },
            saturation: bands.map { $0.saturation / 100 },
            luminance: bands.map { $0.luminance / 100 },
            variance: bands.map { min(max($0.variance, -100), 100) / 100 },
            colorRanges: hsl.colorRanges.prefix(HSLAdjustments.maximumColorRanges).map(colorRange)
        )
    }

    static func colorRange(_ range: HSLColorRange) -> HSL.ColorRange {
        typealias Mapped = HSL.ColorRange
        let bounds = HSLColorRange.rangeBounds
        let clamped = min(max(range.range, bounds.lowerBound), bounds.upperBound)
        // Exponential, so each step of the slider feels alike: ×¼ at 0, ×1 at 50, ×4 at 100.
        let scale = pow(4.0, (clamped - HSLColorRange.defaultRange) / HSLColorRange.defaultRange)
        let chroma = range.chroma
        var hue = atan2(range.b, range.a)
        if hue < 0 { hue += 2 * .pi }
        return Mapped(
            lightness: range.lightness,
            chroma: chroma,
            hue: hue,
            hueWidth: chroma < Mapped.greyChroma ? 0 : min(Mapped.baseHueWidth * scale, .pi),
            chromaWidth: max(chroma * Mapped.baseRelativeChromaWidth, Mapped.minimumChromaWidth) * scale,
            lightnessWidth: Mapped.baseLightnessWidth * scale,
            hueShift: range.adjustments.hue / 100 * HSL.maximumHueShift,
            saturation: range.adjustments.saturation / 100,
            luminance: range.adjustments.luminance / 100,
            variance: min(max(range.adjustments.variance, -100), 100) / 100
        )
    }

    public static func grading(_ grading: ColorGrading) -> Grading {
        func wheel(_ values: ColorWheelValues) -> Grading.Wheel {
            let direction = OKLab.direction(forWheelHue: values.hue)
            let chroma = values.saturation / 100 * Grading.maximumChroma
            return Grading.Wheel(a: direction.a * chroma, b: direction.b * chroma, lightness: values.luminance / 100)
        }
        // Positive balance favours the highlights: the split moves down, so more tones count as highlights.
        let pivot = Grading.middleGreyLightness - 0.25 * grading.balance / 100
        let spacing = 0.18
        return Grading(
            shadows: wheel(grading.shadows),
            midtones: wheel(grading.midtones),
            highlights: wheel(grading.highlights),
            global: wheel(grading.global),
            shadowEdge: min(max(pivot - spacing, 0.1), 0.9),
            highlightEdge: min(max(pivot + spacing, 0.1), 0.95),
            transitionWidth: 0.04 + 0.21 * grading.blending / 100,
            hasEffect: grading.hasVisibleEffect
        )
    }

    /// Straighten angle in radians, positive = clockwise on screen (y axis pointing down).
    /// Render stages convert it to their coordinate system.
    public static func straightenRadians(_ geometry: GeometryAdjustments) -> Double {
        let range = GeometryAdjustments.straightenRange
        return min(max(geometry.straighten, range.lowerBound), range.upperBound) * .pi / 180
    }

    /// Where the frame's corners go under the perspective correction (pixels, y down).
    public struct PerspectiveCorners: Sendable {
        public var topLeft: CGPoint
        public var topRight: CGPoint
        public var bottomLeft: CGPoint
        public var bottomRight: CGPoint

        /// In the order top-left, top-right, bottom-left, bottom-right.
        public var all: [CGPoint] { [topLeft, topRight, bottomLeft, bottomRight] }
    }

    /// How far an edge widens at ±100: 0.5 = by half its length.
    static let perspectiveStrength = 0.5

    /// Perspective as corner positions in a frame of `frameSize`, or `nil` without perspective.
    ///
    /// Only edges grow: vertical > 0 widens the top edge, < 0 the bottom edge; horizontal > 0
    /// makes the right edge taller, < 0 the left one. The opposite edge stays, so the corrected
    /// photo always covers the whole frame and never leaves empty wedges; what moves outside is
    /// cut off by the frame.
    // SPEC: Expand-only correction (no empty corners, no automatic crop needed); no separate
    // aspect slider. Lightroom-style shrinking with "constrain crop" can follow if needed.
    public static func perspectiveCorners(_ geometry: GeometryAdjustments, frameSize: CGSize) -> PerspectiveCorners? {
        guard geometry.hasPerspective else { return nil }
        let range = GeometryAdjustments.perspectiveRange
        func amount(_ value: Double) -> Double {
            min(max(value, range.lowerBound), range.upperBound) / 100 * perspectiveStrength
        }
        let v = amount(geometry.perspectiveVertical)
        let h = amount(geometry.perspectiveHorizontal)
        let w = frameSize.width
        let ht = frameSize.height
        // Half-widths of the top and bottom edges, half-heights of the left and right edges.
        let top = w / 2 * (1 + max(v, 0))
        let bottom = w / 2 * (1 + max(-v, 0))
        let right = ht / 2 * (1 + max(h, 0))
        let left = ht / 2 * (1 + max(-h, 0))
        let cx = w / 2
        let cy = ht / 2
        return PerspectiveCorners(
            topLeft: CGPoint(x: cx - top, y: cy - left), topRight: CGPoint(x: cx + top, y: cy - right),
            bottomLeft: CGPoint(x: cx - bottom, y: cy + left), bottomRight: CGPoint(x: cx + bottom, y: cy + right))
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

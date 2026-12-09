import Foundation

extension ParameterMapping {
    /// Inputs for the curves kernel: lookup tables sampled from the curves.
    public struct Curves: Sendable, Hashable {
        /// Entries per lookup table, at evenly spaced x from 0 to 1 (both included).
        public static let sampleCount = 1024

        /// Largest hue rotation of the Hue vs Hue curve at the top or bottom edge, in radians
        /// (60°). Twice the HSL slider range, because a curve point usually affects a narrower range.
        public static let maximumHueShift = Double.pi / 3

        /// Strength of the Hue vs Luminance curve at its edges: same scale as the HSL
        /// luminance sliders (relative lightness change −1…+1).
        public static let maximumLuminanceChange = 1.0

        /// Tone curves per channel, RGB curve already applied: output for an input brightness
        /// (both gamma-encoded, 0…1). Empty when all tone curves are neutral.
        public var red: [Double] = []
        public var green: [Double] = []
        public var blue: [Double] = []

        /// Hue rotation in radians per OKLCh hue (x = hue / 2π). Empty when neutral, like the
        /// other color tables.
        public var hueShift: [Double] = []
        /// Chroma factor per hue, 0 (grey) … 2.
        public var hueSaturation: [Double] = []
        /// Relative lightness change per hue, −1…+1.
        public var hueLuminance: [Double] = []
        /// Chroma factor per OKLab lightness, 0 … 2.
        public var luminanceSaturation: [Double] = []

        public var hasTone: Bool { !red.isEmpty }
        public var hasColor: Bool {
            !(hueShift.isEmpty && hueSaturation.isEmpty && hueLuminance.isEmpty && luminanceSaturation.isEmpty)
        }
        public var isNeutral: Bool { !hasTone && !hasColor }
    }

    public static func curves(_ curves: CurveAdjustments) -> Curves {
        let count = Curves.sampleCount
        var result = Curves()

        if CurveChannel.toneChannels.contains(where: { !curves.isNeutral($0) }) {
            let rgb = CurveSpline(curves.rgb, channel: .rgb)
            let master = rgb.samples(count: count)
            func combined(_ channel: CurveChannel) -> [Double] {
                let spline = CurveSpline(curves[channel], channel: channel)
                return master.map { spline.value(at: $0) }
            }
            result.red = combined(.red)
            result.green = combined(.green)
            result.blue = combined(.blue)
        }

        /// Curve samples with y = 0.5 mapped to `neutral` and y = 0 / 1 to `neutral ∓ range`.
        func table(_ channel: CurveChannel, neutral: Double, range: Double) -> [Double] {
            guard !curves.isNeutral(channel) else { return [] }
            return CurveSpline(curves[channel], channel: channel).samples(count: count).map {
                neutral + ($0 - CurveChannel.neutralLevel) * 2 * range
            }
        }
        result.hueShift = table(.hueVsHue, neutral: 0, range: Curves.maximumHueShift)
        result.hueSaturation = table(.hueVsSaturation, neutral: 1, range: 1)
        result.hueLuminance = table(.hueVsLuminance, neutral: 0, range: Curves.maximumLuminanceChange)
        result.luminanceSaturation = table(.luminanceVsSaturation, neutral: 1, range: 1)
        return result
    }
}

import Foundation

/// Engine values for sharpening, noise reduction (stage 11), vignette, grain and fade (stage 12).
///
/// Pixel radii refer to the original's pixels. The render stage multiplies them by the render
/// scale (preview pixels per original pixel), so the preview looks like the export
/// (ARCHITECTURE.md §4.2: spatial filters are resolution independent).
extension ParameterMapping {
    public struct Detail: Sendable, Hashable {
        /// `CISharpenLuminance` sharpness, 0…1.5 (0 = off).
        public var sharpness: Double
        /// Sharpening radius in original pixels.
        public var sharpenRadius: Double
        /// Relative luminance change below which sharpening is masked out (0 = no masking).
        public var maskingThreshold: Double
        /// `CINoiseReduction` noise level (0 = off).
        public var luminanceNoiseLevel: Double
        /// Blur radius for colour noise, in original pixels (0 = off).
        public var colorNoiseRadius: Double
    }

    public struct Vignette: Sendable, Hashable {
        /// −1 (black edges) … +1 (white edges).
        public var amount: Double
        /// Normalized distance (1 = edge midpoints of the frame) where the vignette starts.
        public var start: Double
        /// Width of the transition in the same units.
        public var width: Double
        /// −1 rectangle … 0 ellipse … +1 circle.
        public var roundness: Double
    }

    public struct Grain: Sendable, Hashable {
        /// Gain on zero-mean uniform noise, applied in perceptual (gamma ≈ 2.2) units; 0 = off.
        public var amplitude: Double
        /// Grain size as a fraction of the frame's long edge, so preview, thumbnails and export
        /// show the same grain relative to the picture (like grain on film).
        public var sizeFraction: Double
        /// 0 = even, soft grain … 1 = clumpy, gritty grain (blend of a coarser second layer).
        public var roughness: Double
    }

    public struct Fade: Sendable, Hashable {
        /// How far black is lifted, in perceptual units.
        public var lift: Double
        /// How far white is lowered, in perceptual units.
        public var drop: Double
    }

    /// Gain on zero-mean uniform noise (σ ≈ 0.29) at 100: grain with σ ≈ 5 % in perceptual units.
    static let maximumGrainAmplitude = 0.17
    /// Grain size 0…100 → 0.03 % … 0.25 % of the long edge (≈ 2 … 15 px on a 6000 px photo).
    static let grainSizeRange = 0.0003...0.0025
    /// Fade 100 lifts black to 18 % and lowers white by 6 % (perceptual).
    static let maximumFadeLift = 0.18
    static let maximumFadeDrop = 0.06

    // SPEC: Grain size is relative to the frame instead of absolute pixels, so the grain chosen
    // in the fitted preview (and in preset thumbnails) looks the same in the export.
    public static func grain(_ effects: EffectsAdjustments) -> Grain {
        Grain(
            amplitude: effects.grainAmount / 100 * maximumGrainAmplitude,
            sizeFraction: grainSizeRange.lowerBound
                + (grainSizeRange.upperBound - grainSizeRange.lowerBound) * effects.grainSize / 100,
            roughness: effects.grainRoughness / 100)
    }

    public static func fade(_ effects: EffectsAdjustments) -> Fade {
        Fade(lift: effects.fade / 100 * maximumFadeLift, drop: effects.fade / 100 * maximumFadeDrop)
    }

    /// Strength at 100: Lightroom-like 0…150 scale onto `CISharpenLuminance` (whose default is 0.4).
    static let sharpnessPerAmount = 1.0 / 100
    /// At masking 100, sharpening is kept only where it changes luminance by ≥ 25 %.
    static let maximumMaskingThreshold = 0.25
    /// `CINoiseReduction` level at 100 (its default is 0.02; above ~0.06 detail smears).
    static let maximumLuminanceNoiseLevel = 0.06
    /// Colour noise blotches are a few original pixels wide; at 100 they are blurred over 8 px.
    static let maximumColorNoiseRadius = 8.0

    public static func detail(_ detail: DetailAdjustments) -> Detail {
        Detail(
            sharpness: detail.sharpenAmount * sharpnessPerAmount,
            sharpenRadius: detail.sharpenRadius,
            maskingThreshold: detail.sharpenMasking / 100 * maximumMaskingThreshold,
            luminanceNoiseLevel: detail.noiseReductionLuminance / 100 * maximumLuminanceNoiseLevel,
            colorNoiseRadius: detail.noiseReductionColor / 100 * maximumColorNoiseRadius)
    }

    /// Midpoint 0…100 moves the start from 0.3 (close to the center) to 1.0 (edges only);
    /// feather 0…100 widens the transition from 0.1 (hard) to 1.0 (very soft).
    public static func vignette(_ effects: EffectsAdjustments) -> Vignette {
        Vignette(
            amount: effects.vignetteAmount / 100,
            start: 0.3 + 0.7 * effects.vignetteMidpoint / 100,
            width: 0.1 + 0.9 * effects.vignetteFeather / 100,
            roundness: effects.vignetteRoundness / 100)
    }
}

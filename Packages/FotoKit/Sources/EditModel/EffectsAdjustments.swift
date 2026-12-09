import Foundation

/// Effects (PRODUCT_SPEC.md §5 tool 9, ranges in §6). UI values. Vignette and grain follow the crop.
public struct EffectsAdjustments: Codable, Sendable, Hashable {
    /// −100…+100: negative darkens the edges, positive lightens them.
    public var vignetteAmount: Double = 0
    /// 0…100: how far from the center the vignette starts (higher = only the corners).
    public var vignetteMidpoint: Double = 50
    /// 0…100: softness of the transition.
    public var vignetteFeather: Double = 50
    /// −100…+100: −100 follows the rectangle of the photo, 0 an ellipse, +100 a circle.
    public var vignetteRoundness: Double = 0
    /// 0…100: strength of the film grain (added in schema 15).
    public var grainAmount: Double = 0
    /// 0…100: size of the grains, relative to the frame (fine … coarse).
    public var grainSize: Double = 25
    /// 0…100: irregularity; low = even, soft grain, high = clumpy, gritty grain.
    public var grainRoughness: Double = 50
    /// 0…100: lifts the blacks and softens the whites like a faded print (added in schema 15).
    public var fade: Double = 0

    public init() {}

    /// Like every group: unchanged from the defaults (also marks the tab).
    public var isNeutral: Bool { self == EffectsAdjustments() }

    /// Whether rendering changes pixels; shape settings alone do nothing without an amount.
    public var hasVisibleEffect: Bool { vignetteAmount != 0 || grainAmount != 0 || fade != 0 }
}

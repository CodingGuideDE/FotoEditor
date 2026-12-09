import Foundation

/// Sharpening and noise reduction (PRODUCT_SPEC.md §5 tool 8, ranges in §6). UI values.
// SPEC: Clarity, texture and dehaze belong to this tool too and follow later in M5.
public struct DetailAdjustments: Codable, Sendable, Hashable {
    /// 0…150.
    public var sharpenAmount: Double = 0
    /// Radius in pixels of the original, 0.5…3.0.
    public var sharpenRadius: Double = 1
    /// 0…100: 0 sharpens everything, higher values only edges (keeps skin and sky smooth).
    public var sharpenMasking: Double = 0
    /// 0…100.
    public var noiseReductionLuminance: Double = 0
    /// 0…100.
    public var noiseReductionColor: Double = 0

    public init() {}

    /// Like every group: unchanged from the defaults (also marks the tab).
    public var isNeutral: Bool { self == DetailAdjustments() }

    /// Whether rendering changes pixels; radius and masking alone do nothing without an amount.
    public var hasVisibleEffect: Bool {
        sharpenAmount > 0 || noiseReductionLuminance > 0 || noiseReductionColor > 0
    }
}

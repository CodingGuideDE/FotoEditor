import Foundation

/// A mask with its own adjustments (PRODUCT_SPEC.md §7, ARCHITECTURE.md §3.2).
/// Masks are applied in order, top to bottom.
public struct LocalAdjustmentMask: Codable, Sendable, Hashable, Identifiable {
    public static let opacityRange: ClosedRange<Double> = 0...100

    public var id: UUID
    public var name: String
    public var isEnabled: Bool
    public var isInverted: Bool
    /// 0…100.
    public var opacity: Double
    /// Combined in order. The first component's operation is ignored (it starts from empty).
    public var components: [MaskComponent]
    public var adjustments: LocalAdjustments

    public init(
        id: UUID = UUID(), name: String, isEnabled: Bool = true, isInverted: Bool = false, opacity: Double = 100,
        components: [MaskComponent], adjustments: LocalAdjustments = LocalAdjustments()
    ) {
        self.id = id
        self.name = name
        self.isEnabled = isEnabled
        self.isInverted = isInverted
        self.opacity = opacity
        self.components = components
        self.adjustments = adjustments
    }

    /// Whether rendering this mask can change the image.
    public var hasVisibleEffect: Bool {
        isEnabled && opacity > 0 && !components.isEmpty && !adjustments.isNeutral
    }
}

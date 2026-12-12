import Foundation

/// Geometry of the edit (PRODUCT_SPEC.md §6), applied in this order (`GeometryMapping`):
/// 1. turn by quarter turns and mirror: the **frame** gets the turned photo's size,
/// 2. perspective correction inside the frame,
/// 3. straighten: turn around the frame's center,
/// 4. crop: a rect in the frame (normalized, top-left origin).
/// Without turns, flips and perspective the frame is the original, so crops from before these
/// existed keep their meaning. Masks stay on the original photo and follow every step.
public struct GeometryAdjustments: Codable, Sendable, Hashable {
    /// UI range of `straighten` in degrees (PRODUCT_SPEC.md §6).
    public static let straightenRange: ClosedRange<Double> = -45...45

    /// Crop in normalized coordinates of the straightened frame. `.full` = no crop.
    public var crop: NormalizedRect = .full
    /// Format constraint of the crop box.
    public var cropAspect = CropAspect()
    /// Rotation of the photo in degrees, positive = clockwise on screen. Added in schema v8.
    public var straighten: Double = 0
    /// Quarter turns clockwise, 0…3. Added in schema v17.
    public var quarterTurns: Int = 0
    /// Mirrored left ↔ right after the quarter turns (on screen). Schema v17.
    public var flipHorizontal = false
    /// Mirrored top ↔ bottom after the quarter turns (on screen). Schema v17.
    public var flipVertical = false
    /// Perspective, UI values −100…+100 (PRODUCT_SPEC.md §6), in the turned frame. Vertical
    /// > 0 widens the top edge (straightens lines that converge upwards); horizontal > 0 makes
    /// the right edge taller. Schema v17.
    public var perspectiveVertical: Double = 0
    public var perspectiveHorizontal: Double = 0

    /// UI range of the perspective sliders.
    public static let perspectiveRange: ClosedRange<Double> = -100...100

    public init() {}

    /// A chosen aspect ratio alone (e.g. "Original" with the full image) does not count as an edit.
    public var isNeutral: Bool { crop == .full && straighten == 0 && !changesFrame }

    /// Whether turns, flips or perspective change the frame the crop and straighten refer to.
    public var changesFrame: Bool {
        normalizedQuarterTurns != 0 || flipHorizontal || flipVertical || hasPerspective
    }

    public var hasPerspective: Bool { perspectiveVertical != 0 || perspectiveHorizontal != 0 }

    /// `quarterTurns` in 0…3.
    public var normalizedQuarterTurns: Int { ((quarterTurns % 4) + 4) % 4 }

    /// Size of the frame for a photo of `size`: width and height swap after an odd number of turns.
    public func frameSize(for size: CGSize) -> CGSize {
        normalizedQuarterTurns % 2 == 1 ? CGSize(width: size.height, height: size.width) : size
    }
}

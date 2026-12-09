import Foundation

/// Geometry of the edit: straighten and crop. 90° rotation, flip and perspective follow
/// (PRODUCT_SPEC.md §6).
///
/// Straightening turns the photo around its center inside a frame of the original's size; the
/// crop is a rect in that frame (normalized, top-left origin). At 0° the frame is the original,
/// so crops from before straightening existed keep their meaning.
public struct GeometryAdjustments: Codable, Sendable, Hashable {
    /// UI range of `straighten` in degrees (PRODUCT_SPEC.md §6).
    public static let straightenRange: ClosedRange<Double> = -45...45

    /// Crop in normalized coordinates of the straightened frame. `.full` = no crop.
    public var crop: NormalizedRect = .full
    /// Format constraint of the crop box.
    public var cropAspect = CropAspect()
    /// Rotation of the photo in degrees, positive = clockwise on screen. Added in schema v8.
    public var straighten: Double = 0

    public init() {}

    /// Only crop and straighten change pixels. A chosen aspect ratio alone (e.g. "Original"
    /// with the full image) does not count as an edit.
    public var isNeutral: Bool { crop == .full && straighten == 0 }
}

import Foundation

/// A point in normalized coordinates of the oriented original image (PRODUCT_SPEC.md §7):
/// `x` 0…1 from left to right (fraction of the width), `y` 0…1 from top to bottom (fraction of
/// the height). Values outside 0…1 are allowed (e.g. a gradient line that starts off-image).
public struct NormalizedPoint: Codable, Sendable, Hashable {
    public var x: Double
    public var y: Double

    public init(x: Double, y: Double) {
        self.x = x
        self.y = y
    }
}

import Foundation

/// Elliptical (radial) gradient: full effect inside, fading to no effect at the ellipse edge.
///
/// `radiusX` is the semi-axis along the ellipse's own x axis as a fraction of the image width,
/// `radiusY` the other semi-axis as a fraction of the image height. The ellipse is rotated by
/// `rotationDegrees` (clockwise on screen) in pixel space, so it keeps its shape on any aspect ratio.
public struct RadialGradientMask: Codable, Sendable, Hashable {
    public static let featherRange: ClosedRange<Double> = 0...100

    public var center: NormalizedPoint
    public var radiusX: Double
    public var radiusY: Double
    public var rotationDegrees: Double
    /// Softness of the edge, 0…100: 0 = hard edge, 100 = fades from the center outwards.
    public var feather: Double

    public init(
        center: NormalizedPoint = NormalizedPoint(x: 0.5, y: 0.5),
        radiusX: Double = 0.3,
        radiusY: Double = 0.3,
        rotationDegrees: Double = 0,
        feather: Double = 50
    ) {
        self.center = center
        self.radiusX = radiusX
        self.radiusY = radiusY
        self.rotationDegrees = rotationDegrees
        self.feather = feather
    }
}

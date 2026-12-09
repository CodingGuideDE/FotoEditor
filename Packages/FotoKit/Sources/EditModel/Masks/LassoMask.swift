import Foundation

/// Freehand lasso: areas encircled with the mouse. Regions are applied in order; a region
/// drawn in subtract mode removes its area from what came before. The edge softness applies
/// to the whole mask and can be changed after drawing.
public struct LassoMask: Codable, Sendable, Hashable {
    public static let featherRange: ClosedRange<Double> = 0...100
    public static let defaultFeather = 20.0

    /// One closed outline. The last point connects back to the first.
    public struct Region: Codable, Sendable, Hashable {
        public var points: [NormalizedPoint]
        public var isSubtracting: Bool

        public init(points: [NormalizedPoint], isSubtracting: Bool = false) {
            self.points = points
            self.isSubtracting = isSubtracting
        }

        /// An outline needs at least three points to enclose an area.
        public var enclosesArea: Bool { points.count >= 3 }
    }

    public var regions: [Region]
    /// Softness of the edge, 0 (hard) … 100 (very soft).
    public var feather: Double

    public init(regions: [Region] = [], feather: Double = LassoMask.defaultFeather) {
        self.regions = regions
        self.feather = feather
    }
}

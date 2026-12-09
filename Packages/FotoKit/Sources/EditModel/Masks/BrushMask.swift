import Foundation

/// Hand-painted mask: strokes are applied in order; eraser strokes remove coverage.
public struct BrushMask: Codable, Sendable, Hashable {
    public struct Stroke: Codable, Sendable, Hashable {
        public static let radiusRange: ClosedRange<Double> = 0.2...25
        public static let featherRange: ClosedRange<Double> = 0...100
        public static let flowRange: ClosedRange<Double> = 1...100

        /// Path of the brush center.
        public var points: [NormalizedPoint]
        /// Brush radius in percent of the image's long edge, 0.2…25 (resolution independent).
        public var radius: Double
        /// Softness of the brush edge, 0…100.
        public var feather: Double
        /// Opacity added per stroke, 1…100. Overlapping strokes build up.
        public var flow: Double
        public var isEraser: Bool

        public init(points: [NormalizedPoint] = [], radius: Double, feather: Double, flow: Double, isEraser: Bool) {
            self.points = points
            self.radius = radius
            self.feather = feather
            self.flow = flow
            self.isEraser = isEraser
        }
    }

    public var strokes: [Stroke]

    public init(strokes: [Stroke] = []) {
        self.strokes = strokes
    }
}

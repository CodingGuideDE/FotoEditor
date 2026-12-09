import Foundation

/// Linear gradient: full effect at `start`, fading smoothly to no effect at `end`.
/// The transition runs along the line start → end; the two lines perpendicular to it through
/// `start` and `end` are the handles on the canvas. Moving them rotates the gradient and changes
/// how soft it is.
public struct LinearGradientMask: Codable, Sendable, Hashable {
    public var start: NormalizedPoint
    public var end: NormalizedPoint

    /// Default: from the top of the photo down to the middle (e.g. for a sky).
    public init(
        start: NormalizedPoint = NormalizedPoint(x: 0.5, y: 0.1),
        end: NormalizedPoint = NormalizedPoint(x: 0.5, y: 0.5)
    ) {
        self.start = start
        self.end = end
    }
}

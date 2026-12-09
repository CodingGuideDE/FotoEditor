import Foundation

/// Editing rules for curve points. Points always stay sorted by x, so the index of a point
/// that is being dragged never changes.
public enum CurveEditing {
    /// Smallest horizontal distance between two points.
    public static let minimumGap = 0.01

    /// When the first point is added to a flat curve, two neutral anchors are added this far to
    /// each side, so dragging the point changes only nearby colors instead of the whole curve.
    // SPEC: PRODUCT_SPEC doesn't describe how hue curves are edited; local anchors are an assumption.
    public static let anchorDistance = 0.1

    /// Adds a point on the curve at `x` (its y is the curve's current value there).
    /// Returns the new points and the index of the added point, or `nil` when the curve is
    /// full or another point is too close.
    public static func insert(
        at x: Double, into points: [CurvePoint], channel: CurveChannel
    ) -> (points: [CurvePoint], index: Int)? {
        let x = clampX(x, channel: channel)
        guard points.count < CurveAdjustments.maximumPoints,
            !points.contains(where: { distance($0.x, x, channel: channel) < minimumGap })
        else { return nil }

        let y = CurveSpline(points, channel: channel).value(at: x)
        var result = points
        result.append(CurvePoint(x: x, y: y))
        if !channel.isTone, points.isEmpty {
            for offset in [-anchorDistance, anchorDistance] {
                var anchorX = x + offset
                if channel.isPeriodic {
                    anchorX -= floor(anchorX)
                } else if anchorX < 0 || anchorX > 1 {
                    continue
                }
                result.append(CurvePoint(x: anchorX, y: CurveChannel.neutralLevel))
            }
        }
        result.sort { $0.x < $1.x }
        guard let index = result.firstIndex(where: { $0.x == x }) else { return nil }
        return (result, index)
    }

    /// Moves the point at `index` towards `target`. It can't pass its neighbors, and the end
    /// points of a tone curve can't move past each other.
    public static func move(
        _ index: Int, to target: CurvePoint, in points: [CurvePoint], channel: CurveChannel
    ) -> [CurvePoint] {
        guard points.indices.contains(index) else { return points }
        var lower = 0.0
        var upper = channel.isPeriodic ? 1 - minimumGap : 1
        if index > 0 { lower = points[index - 1].x + minimumGap }
        if index < points.count - 1 { upper = points[index + 1].x - minimumGap }
        var result = points
        result[index] = CurvePoint(
            x: lower <= upper ? min(max(target.x, lower), upper) : points[index].x,
            y: min(max(target.y, 0), 1))
        return result
    }

    /// Whether the point at `index` can be removed. Tone curves keep their two end points.
    public static func canRemove(_ index: Int, from points: [CurvePoint], channel: CurveChannel) -> Bool {
        guard points.indices.contains(index) else { return false }
        if channel.isTone {
            return index != 0 && index != points.count - 1
        }
        return true
    }

    public static func remove(_ index: Int, from points: [CurvePoint], channel: CurveChannel) -> [CurvePoint] {
        guard canRemove(index, from: points, channel: channel) else { return points }
        var result = points
        result.remove(at: index)
        return result
    }

    private static func clampX(_ x: Double, channel: CurveChannel) -> Double {
        channel.isPeriodic ? x - floor(x) : min(max(x, 0), 1)
    }

    private static func distance(_ a: Double, _ b: Double, channel: CurveChannel) -> Double {
        let d = abs(a - b)
        return channel.isPeriodic ? min(d, 1 - d) : d
    }
}

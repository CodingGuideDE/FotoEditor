import Foundation

/// Smooth curve through the control points of a `CurveChannel`.
///
/// Uses monotone cubic Hermite interpolation (Fritsch–Carlson): the curve passes through every
/// point and never overshoots between two of them, so a tone curve with rising points stays
/// rising and a flat stretch between two equal points stays flat. Shared by the curve editor
/// (drawing) and the render engine (lookup tables), so both show the same curve.
public struct CurveSpline: Sendable {
    private let xs: [Double]
    private let ys: [Double]
    private let tangents: [Double]
    private let constant: Double?
    private let periodic: Bool

    public init(_ points: [CurvePoint], channel: CurveChannel) {
        periodic = channel.isPeriodic
        let sorted = points.sorted { $0.x < $1.x }
        guard let first = sorted.first, let last = sorted.last else {
            // No points: the neutral curve.
            constant = channel.isTone ? nil : CurveChannel.neutralLevel
            xs = [0, 1]
            ys = [0, 1]
            tangents = [1, 1]
            return
        }
        guard sorted.count > 1 else {
            constant = first.y
            xs = []
            ys = []
            tangents = []
            return
        }
        constant = nil
        var nodes = sorted
        if periodic {
            // Copies one period to each side, so the curve joins smoothly at 0 = 1.
            nodes.insert(CurvePoint(x: last.x - 1, y: last.y), at: 0)
            nodes.append(CurvePoint(x: first.x + 1, y: first.y))
        }
        xs = nodes.map(\.x)
        ys = nodes.map(\.y)
        tangents = Self.monotoneTangents(xs: xs, ys: ys)
    }

    /// Curve value at `x`. Outside the first and last point the curve stays flat
    /// (periodic curves wrap around instead).
    public func value(at x: Double) -> Double {
        if let constant { return constant }
        var x = x
        if periodic {
            x -= floor(x)
        }
        guard let firstX = xs.first, let lastX = xs.last else { return x }
        if x <= firstX { return ys[0] }
        if x >= lastX { return ys[ys.count - 1] }
        // Binary search for the segment containing x.
        var low = 0
        var high = xs.count - 1
        while high - low > 1 {
            let mid = (low + high) / 2
            if xs[mid] <= x { low = mid } else { high = mid }
        }
        let h = xs[high] - xs[low]
        guard h > 0 else { return ys[low] }
        let t = (x - xs[low]) / h
        let t2 = t * t
        let t3 = t2 * t
        let h00 = 2 * t3 - 3 * t2 + 1
        let h10 = t3 - 2 * t2 + t
        let h01 = -2 * t3 + 3 * t2
        let h11 = t3 - t2
        return h00 * ys[low] + h10 * h * tangents[low] + h01 * ys[high] + h11 * h * tangents[high]
    }

    /// `count` values at evenly spaced x from 0 to 1 (both included).
    public func samples(count: Int) -> [Double] {
        guard count > 1 else { return [value(at: 0)] }
        return (0..<count).map { value(at: Double($0) / Double(count - 1)) }
    }

    private static func monotoneTangents(xs: [Double], ys: [Double]) -> [Double] {
        let n = xs.count
        var slopes = [Double](repeating: 0, count: n - 1)
        for k in 0..<(n - 1) {
            let dx = xs[k + 1] - xs[k]
            slopes[k] = dx > 0 ? (ys[k + 1] - ys[k]) / dx : 0
        }
        var tangents = [Double](repeating: 0, count: n)
        tangents[0] = slopes[0]
        tangents[n - 1] = slopes[n - 2]
        for k in 1..<(n - 1) {
            tangents[k] = slopes[k - 1] * slopes[k] > 0 ? (slopes[k - 1] + slopes[k]) / 2 : 0
        }
        for k in 0..<(n - 1) {
            guard slopes[k] != 0 else {
                tangents[k] = 0
                tangents[k + 1] = 0
                continue
            }
            let alpha = tangents[k] / slopes[k]
            let beta = tangents[k + 1] / slopes[k]
            let length = alpha * alpha + beta * beta
            if length > 9 {
                let tau = 3 / length.squareRoot()
                tangents[k] = tau * alpha * slopes[k]
                tangents[k + 1] = tau * beta * slopes[k]
            }
        }
        return tangents
    }
}

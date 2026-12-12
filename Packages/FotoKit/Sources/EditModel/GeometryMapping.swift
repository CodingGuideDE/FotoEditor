import CoreGraphics
import Foundation

/// Where a point of the original photo ends up in the frame, and back (GeometryAdjustments:
/// turns and flips → perspective → straighten). The render pipeline applies the same steps to
/// the pixels (`RenderPipeline.framed`), the canvas uses this for masks, handles and clicks.
///
/// Pixel coordinates here have a top-left origin and y pointing down: the photo spans
/// `imageSize`, the frame `frameSize` (swapped after an odd number of quarter turns).
public struct GeometryMapping: Sendable {
    public let imageSize: CGSize
    public let frameSize: CGSize
    /// Turns and flips, photo pixels → frame pixels.
    private let orientation: CGAffineTransform
    /// Perspective inside the frame; `nil` without perspective.
    private let perspective: Homography?
    /// Straighten angle, clockwise on screen.
    private let radians: Double

    public init(geometry: GeometryAdjustments, imageSize: CGSize) {
        self.imageSize = imageSize
        frameSize = geometry.frameSize(for: imageSize)
        orientation = Self.orientationTransform(geometry, imageSize: imageSize)
        radians = ParameterMapping.straightenRadians(geometry)
        if let corners = ParameterMapping.perspectiveCorners(geometry, frameSize: frameSize) {
            let rect = [
                CGPoint(x: 0, y: 0), CGPoint(x: frameSize.width, y: 0), CGPoint(x: 0, y: frameSize.height),
                CGPoint(x: frameSize.width, y: frameSize.height),
            ]
            perspective = Homography(from: rect, to: corners.all)
        } else {
            perspective = nil
        }
    }

    // MARK: Points

    /// Photo pixel → frame pixel.
    public func framePixel(fromPhoto point: CGPoint) -> CGPoint {
        var p = point.applying(orientation)
        if let perspective { p = perspective.apply(p) }
        return rotated(p, by: radians)
    }

    /// Frame pixel → photo pixel.
    public func photoPixel(fromFrame point: CGPoint) -> CGPoint {
        var p = rotated(point, by: -radians)
        if let perspective { p = perspective.inverse.apply(p) }
        return p.applying(orientation.inverted())
    }

    /// Normalized photo point → normalized frame point.
    public func framePoint(_ point: NormalizedPoint) -> NormalizedPoint {
        let p = framePixel(fromPhoto: CGPoint(x: point.x * imageSize.width, y: point.y * imageSize.height))
        return NormalizedPoint(x: p.x / max(frameSize.width, 1), y: p.y / max(frameSize.height, 1))
    }

    /// Normalized frame point → normalized photo point.
    public func photoPoint(_ point: NormalizedPoint) -> NormalizedPoint {
        let p = photoPixel(fromFrame: CGPoint(x: point.x * frameSize.width, y: point.y * frameSize.height))
        return NormalizedPoint(x: p.x / max(imageSize.width, 1), y: p.y / max(imageSize.height, 1))
    }

    // MARK: Directions

    /// A direction on the photo (pixel units) as it appears in the frame: turns, flips and
    /// straighten, without perspective (which bends directions differently at every point).
    public func frameVector(fromPhoto vector: CGVector) -> CGVector {
        let v = CGPoint(x: vector.dx, y: vector.dy).applying(linearOrientation)
        let r = rotated(v, by: radians, around: .zero)
        return CGVector(dx: r.x, dy: r.y)
    }

    /// Inverse of `frameVector(fromPhoto:)`.
    public func photoVector(fromFrame vector: CGVector) -> CGVector {
        let r = rotated(CGPoint(x: vector.dx, y: vector.dy), by: -radians, around: .zero)
        let v = r.applying(linearOrientation.inverted())
        return CGVector(dx: v.x, dy: v.y)
    }

    /// Whether turns and flips mirror the photo (an odd number of flips): angles on the photo
    /// then run the other way round on screen.
    public var isMirrored: Bool { orientation.a * orientation.d - orientation.b * orientation.c < 0 }

    // MARK: Private

    private var linearOrientation: CGAffineTransform {
        CGAffineTransform(a: orientation.a, b: orientation.b, c: orientation.c, d: orientation.d, tx: 0, ty: 0)
    }

    private func rotated(_ point: CGPoint, by angle: Double) -> CGPoint {
        rotated(point, by: angle, around: CGPoint(x: frameSize.width / 2, y: frameSize.height / 2))
    }

    /// Turns `point` around `center` by `angle`, clockwise on screen (y down).
    private func rotated(_ point: CGPoint, by angle: Double, around center: CGPoint) -> CGPoint {
        guard angle != 0 else { return point }
        let dx = point.x - center.x
        let dy = point.y - center.y
        return CGPoint(
            x: center.x + dx * cos(angle) - dy * sin(angle), y: center.y + dx * sin(angle) + dy * cos(angle))
    }

    /// Quarter turns clockwise, then the flips, as an affine map of pixels (y down).
    public static func orientationTransform(_ geometry: GeometryAdjustments, imageSize: CGSize) -> CGAffineTransform {
        let w = imageSize.width
        let h = imageSize.height
        var transform: CGAffineTransform
        switch geometry.normalizedQuarterTurns {
        case 1: transform = CGAffineTransform(a: 0, b: 1, c: -1, d: 0, tx: h, ty: 0)  // (x, y) → (h − y, x)
        case 2: transform = CGAffineTransform(a: -1, b: 0, c: 0, d: -1, tx: w, ty: h)
        case 3: transform = CGAffineTransform(a: 0, b: -1, c: 1, d: 0, tx: 0, ty: w)  // (x, y) → (y, w − x)
        default: transform = .identity
        }
        let frame = geometry.frameSize(for: imageSize)
        if geometry.flipHorizontal {
            transform = transform.concatenating(CGAffineTransform(a: -1, b: 0, c: 0, d: 1, tx: frame.width, ty: 0))
        }
        if geometry.flipVertical {
            transform = transform.concatenating(CGAffineTransform(a: 1, b: 0, c: 0, d: -1, tx: 0, ty: frame.height))
        }
        return transform
    }
}

/// Projective map of the plane (3 × 3 matrix, row-major, h33 = 1).
struct Homography: Sendable {
    let m: [Double]

    init(matrix: [Double]) {
        m = matrix
    }

    /// The map that sends each of the four points `from` to the point at the same index of `to`.
    init?(from: [CGPoint], to: [CGPoint]) {
        guard from.count == 4, to.count == 4 else { return nil }
        // Standard 8 × 8 system for h11 … h32.
        var rows: [[Double]] = []
        for (p, q) in zip(from, to) {
            let (x, y, u, v) = (Double(p.x), Double(p.y), Double(q.x), Double(q.y))
            rows.append([x, y, 1, 0, 0, 0, -u * x, -u * y, u])
            rows.append([0, 0, 0, x, y, 1, -v * x, -v * y, v])
        }
        guard let solution = Self.solve(rows) else { return nil }
        m = solution + [1]
    }

    func apply(_ p: CGPoint) -> CGPoint {
        let x = Double(p.x)
        let y = Double(p.y)
        let w = m[6] * x + m[7] * y + m[8]
        guard abs(w) > 1e-12 else { return p }
        return CGPoint(x: (m[0] * x + m[1] * y + m[2]) / w, y: (m[3] * x + m[4] * y + m[5]) / w)
    }

    var inverse: Homography {
        let (a, b, c, d, e, f, g, h, i) = (m[0], m[1], m[2], m[3], m[4], m[5], m[6], m[7], m[8])
        let adjugate = [
            e * i - f * h, c * h - b * i, b * f - c * e,
            f * g - d * i, a * i - c * g, c * d - a * f,
            d * h - e * g, b * g - a * h, a * e - b * d,
        ]
        let scale = abs(adjugate[8]) > 1e-12 ? adjugate[8] : 1
        return Homography(matrix: adjugate.map { $0 / scale })
    }

    /// Gaussian elimination with partial pivoting on an augmented n × (n + 1) matrix.
    private static func solve(_ input: [[Double]]) -> [Double]? {
        var a = input
        let n = a.count
        for column in 0..<n {
            guard let pivot = (column..<n).max(by: { abs(a[$0][column]) < abs(a[$1][column]) }),
                abs(a[pivot][column]) > 1e-12
            else { return nil }
            a.swapAt(column, pivot)
            for row in 0..<n where row != column {
                let factor = a[row][column] / a[column][column]
                guard factor != 0 else { continue }
                for k in column...n { a[row][k] -= factor * a[column][k] }
            }
        }
        return (0..<n).map { a[$0][n] / a[$0][$0] }
    }
}

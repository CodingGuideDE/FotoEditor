import CoreGraphics
import EditModel

/// Maps between view points of the canvas (top-left origin) and normalized coordinates of the
/// whole photo, which is what masks store.
///
/// Outside the crop tool the canvas shows only the crop, placed by the zoom `viewport`
/// (ImageCanvas). `imageRect` is where the *whole* photo would lie in the view, so it can extend
/// beyond the canvas; `visibleRect` is the part that is actually drawn.
struct CanvasMapping {
    /// Where the whole photo lies in the view (partly off-screen when cropped or zoomed).
    let imageRect: CGRect
    /// The drawn part of the photo (the crop, cut to the canvas when zoomed) in the view.
    let visibleRect: CGRect
    /// Straighten angle in degrees (clockwise on screen). Masks are stored on the unturned
    /// photo; on screen the photo is turned around its center by this angle.
    let straightenDegrees: Double

    init?(
        imageSize: CGSize, crop: NormalizedRect = .full, straighten: Double = 0, viewport: CanvasViewport = .fit,
        viewSize: CGSize
    ) {
        straightenDegrees = straighten
        let cropSize = CGSize(width: imageSize.width * crop.width, height: imageSize.height * crop.height)
        guard cropSize.width > 0, cropSize.height > 0, viewSize.width > 0, viewSize.height > 0 else { return nil }
        // Same placement as the canvas draws the cropped image.
        let displayed = viewport.displayedRect(contentSize: cropSize, viewSize: viewSize)
        visibleRect = displayed.intersection(CGRect(origin: .zero, size: viewSize))
        let scale = displayed.width / cropSize.width
        let photoSize = CGSize(width: imageSize.width * scale, height: imageSize.height * scale)
        imageRect = CGRect(
            x: displayed.minX - crop.x * photoSize.width, y: displayed.minY - crop.y * photoSize.height,
            width: photoSize.width, height: photoSize.height)
    }

    /// `imageRect` is the straightened frame; the photo is turned around its center inside it.
    private var radians: Double { straightenDegrees * .pi / 180 }

    /// Turns a view vector by `angle` (y down, so positive is clockwise on screen).
    private static func rotated(_ vector: CGVector, by angle: Double) -> CGVector {
        CGVector(
            dx: vector.dx * cos(angle) - vector.dy * sin(angle), dy: vector.dx * sin(angle) + vector.dy * cos(angle))
    }

    func viewPoint(_ point: NormalizedPoint) -> CGPoint {
        let offset = Self.rotated(
            CGVector(dx: (point.x - 0.5) * imageRect.width, dy: (point.y - 0.5) * imageRect.height), by: radians)
        return CGPoint(x: imageRect.midX + offset.dx, y: imageRect.midY + offset.dy)
    }

    func normalized(_ point: CGPoint) -> NormalizedPoint {
        let offset = Self.rotated(CGVector(dx: point.x - imageRect.midX, dy: point.y - imageRect.midY), by: -radians)
        return NormalizedPoint(x: 0.5 + offset.dx / imageRect.width, y: 0.5 + offset.dy / imageRect.height)
    }

    /// A view distance as a fraction of the photo width / height along the photo's own axes.
    func normalizedDelta(_ translation: CGSize) -> (dx: Double, dy: Double) {
        let vector = Self.rotated(CGVector(dx: translation.width, dy: translation.height), by: -radians)
        return (vector.dx / imageRect.width, vector.dy / imageRect.height)
    }

    /// Length in view points of the photo's long edge (brush sizes are relative to it).
    var longEdge: CGFloat { max(imageRect.width, imageRect.height) }
}

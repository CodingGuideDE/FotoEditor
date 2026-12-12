import CoreGraphics
import EditModel

/// Maps between view points of the canvas (top-left origin) and normalized coordinates of the
/// whole, unturned photo, which is what masks store.
///
/// Outside the crop tool the canvas shows only the crop of the frame (the photo turned,
/// mirrored, perspective-corrected and straightened, `GeometryMapping`), placed by the zoom
/// `viewport` (ImageCanvas). `frameRect` is where the *whole* frame would lie in the view, so it
/// can extend beyond the canvas; `visibleRect` is the part that is actually drawn.
struct CanvasMapping {
    /// Where the whole frame lies in the view (partly off-screen when cropped or zoomed).
    let frameRect: CGRect
    /// The drawn part of the photo (the crop, cut to the canvas when zoomed) in the view.
    let visibleRect: CGRect
    /// Photo ↔ frame, in pixels of the photo the canvas shows.
    let geometry: GeometryMapping
    /// View points per photo pixel.
    let scale: CGFloat

    init?(
        imageSize: CGSize, geometry adjustments: GeometryAdjustments = GeometryAdjustments(),
        viewport: CanvasViewport = .fit, viewSize: CGSize
    ) {
        geometry = GeometryMapping(geometry: adjustments, imageSize: imageSize)
        let frameSize = geometry.frameSize
        let crop = adjustments.crop
        let cropSize = CGSize(width: frameSize.width * crop.width, height: frameSize.height * crop.height)
        guard cropSize.width > 0, cropSize.height > 0, viewSize.width > 0, viewSize.height > 0 else { return nil }
        // Same placement as the canvas draws the cropped image.
        let displayed = viewport.displayedRect(contentSize: cropSize, viewSize: viewSize)
        visibleRect = displayed.intersection(CGRect(origin: .zero, size: viewSize))
        scale = displayed.width / cropSize.width
        let size = CGSize(width: frameSize.width * scale, height: frameSize.height * scale)
        frameRect = CGRect(
            x: displayed.minX - crop.x * size.width, y: displayed.minY - crop.y * size.height,
            width: size.width, height: size.height)
    }

    /// The unturned photo's width and height in view points (gradient radii are relative to them).
    var photoSize: CGSize {
        CGSize(width: geometry.imageSize.width * scale, height: geometry.imageSize.height * scale)
    }

    func viewPoint(_ point: NormalizedPoint) -> CGPoint {
        let frame = geometry.framePoint(point)
        return CGPoint(x: frameRect.minX + frame.x * frameRect.width, y: frameRect.minY + frame.y * frameRect.height)
    }

    func normalized(_ point: CGPoint) -> NormalizedPoint {
        geometry.photoPoint(
            NormalizedPoint(
                x: (point.x - frameRect.minX) / max(frameRect.width, 1),
                y: (point.y - frameRect.minY) / max(frameRect.height, 1)))
    }

    /// A view distance as a fraction of the photo width / height along the photo's own axes.
    func normalizedDelta(_ translation: CGSize) -> (dx: Double, dy: Double) {
        let vector = geometry.photoVector(
            fromFrame: CGVector(dx: translation.width / scale, dy: translation.height / scale))
        return (vector.dx / max(geometry.imageSize.width, 1), vector.dy / max(geometry.imageSize.height, 1))
    }

    /// A direction on the photo as a unit vector on screen (turns, flips and straighten).
    func screenDirection(ofPhoto vector: CGVector) -> CGVector {
        Self.unit(geometry.frameVector(fromPhoto: vector))
    }

    /// A direction on screen as a unit vector on the photo.
    func photoDirection(ofScreen vector: CGVector) -> CGVector {
        Self.unit(geometry.photoVector(fromFrame: vector))
    }

    /// Length in view points of the photo's long edge (brush sizes are relative to it).
    var longEdge: CGFloat { max(photoSize.width, photoSize.height) }

    private static func unit(_ vector: CGVector) -> CGVector {
        let length = max(hypot(vector.dx, vector.dy), 1e-9)
        return CGVector(dx: vector.dx / length, dy: vector.dy / length)
    }
}

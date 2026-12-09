import Foundation

/// Pure math for the interactive crop box. All inputs and outputs are normalized rects;
/// the math runs in pixel space so aspect ratios are exact for non-square images.
///
/// Every result lies inside the image, respects the aspect ratio (when given) and is at
/// least `minimumSide(for:)` pixels on its short side.
public enum CropGeometry {
    /// The crop can't get smaller than this fraction of the image's short side, so the box
    /// stays grabbable and the result is never degenerate.
    public static let minimumSideFraction = 0.05

    public static func minimumSide(for imageSize: CGSize) -> Double {
        max(1, min(Double(imageSize.width), Double(imageSize.height)) * minimumSideFraction)
    }

    /// Orientation of `crop` as it appears on screen.
    public static func orientation(of crop: NormalizedRect, imageSize: CGSize) -> CropAspect.Orientation {
        let rect = crop.pixelRect(in: imageSize)
        return rect.width >= rect.height ? .landscape : .portrait
    }

    /// The largest rect with `aspect` (pixel width ÷ height) inside the image, centered as
    /// close as possible to the center of `crop`. Used when the user picks a format.
    public static func fitted(_ crop: NormalizedRect, aspect: Double?, imageSize: CGSize) -> NormalizedRect {
        guard let aspect, aspect > 0, imageSize.width > 0, imageSize.height > 0 else { return crop }
        let imageWidth = Double(imageSize.width)
        let imageHeight = Double(imageSize.height)
        let width = min(imageWidth, imageHeight * aspect)
        let height = width / aspect
        let current = crop.pixelRect(in: imageSize)
        let x = clamp(current.midX - width / 2, 0, imageWidth - width)
        let y = clamp(current.midY - height / 2, 0, imageHeight - height)
        return NormalizedRect(pixelRect: PixelRect(x: x, y: y, width: width, height: height), in: imageSize)
    }

    /// Moves the whole box by a normalized delta, stopping at the image edges.
    public static func moved(_ crop: NormalizedRect, dx: Double, dy: Double) -> NormalizedRect {
        var result = crop
        result.x = clamp(crop.x + dx, 0, 1 - crop.width)
        result.y = clamp(crop.y + dy, 0, 1 - crop.height)
        return result
    }

    /// Drags `handle` to the normalized `point`.
    ///
    /// - Free (`aspect == nil`): the handle's edges follow the point.
    /// - Fixed aspect, corner: the opposite corner stays put; the box grows to cover the point.
    /// - Fixed aspect, edge: the opposite edge stays put; the other dimension follows the
    ///   aspect symmetrically around the box's center line.
    public static func resized(
        _ crop: NormalizedRect, handle: CropHandle, to point: (x: Double, y: Double), aspect: Double?,
        imageSize: CGSize
    ) -> NormalizedRect {
        guard imageSize.width > 0, imageSize.height > 0 else { return crop }
        let rect = crop.pixelRect(in: imageSize)
        let pointer = (x: point.x * Double(imageSize.width), y: point.y * Double(imageSize.height))
        let result: PixelRect
        if let aspect, aspect > 0 {
            result = resizedFixed(rect, handle: handle, pointer: pointer, aspect: aspect, imageSize: imageSize)
        } else {
            result = resizedFree(rect, handle: handle, pointer: pointer, imageSize: imageSize)
        }
        return NormalizedRect(pixelRect: result, in: imageSize)
    }

    // MARK: - Private

    private static func resizedFree(
        _ rect: PixelRect, handle: CropHandle, pointer: (x: Double, y: Double), imageSize: CGSize
    ) -> PixelRect {
        let imageWidth = Double(imageSize.width)
        let imageHeight = Double(imageSize.height)
        let minWidth = min(minimumSide(for: imageSize), imageWidth)
        let minHeight = min(minimumSide(for: imageSize), imageHeight)
        var (minX, maxX, minY, maxY) = (rect.x, rect.maxX, rect.y, rect.maxY)
        if handle.horizontal < 0 { minX = clamp(pointer.x, 0, maxX - minWidth) }
        if handle.horizontal > 0 { maxX = clamp(pointer.x, minX + minWidth, imageWidth) }
        if handle.vertical < 0 { minY = clamp(pointer.y, 0, maxY - minHeight) }
        if handle.vertical > 0 { maxY = clamp(pointer.y, minY + minHeight, imageHeight) }
        return PixelRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
    }

    private static func resizedFixed(
        _ rect: PixelRect, handle: CropHandle, pointer: (x: Double, y: Double), aspect: Double, imageSize: CGSize
    ) -> PixelRect {
        let (imageWidth, imageHeight) = (Double(imageSize.width), Double(imageSize.height))
        // Short side ≥ minimum side.
        let minWidth = aspect >= 1 ? minimumSide(for: imageSize) * aspect : minimumSide(for: imageSize)

        if handle.isCorner {
            let sx = Double(handle.horizontal)
            let sy = Double(handle.vertical)
            let anchorX = sx > 0 ? rect.x : rect.maxX
            let anchorY = sy > 0 ? rect.y : rect.maxY
            let availableWidth = sx > 0 ? imageWidth - anchorX : anchorX
            let availableHeight = sy > 0 ? imageHeight - anchorY : anchorY
            var width = max((pointer.x - anchorX) * sx, 0)
            let height = max((pointer.y - anchorY) * sy, 0)
            width = max(width, height * aspect)  // cover the pointer in both directions
            width = min(max(width, minWidth), availableWidth, availableHeight * aspect)
            let newHeight = width / aspect
            return PixelRect(
                x: sx > 0 ? anchorX : anchorX - width, y: sy > 0 ? anchorY : anchorY - newHeight,
                width: width, height: newHeight)
        }

        if handle.horizontal != 0 {
            let sx = Double(handle.horizontal)
            let anchorX = sx > 0 ? rect.x : rect.maxX
            let availableWidth = sx > 0 ? imageWidth - anchorX : anchorX
            var width = max((pointer.x - anchorX) * sx, 0)
            width = min(max(width, minWidth), availableWidth, imageHeight * aspect)
            let height = width / aspect
            let midY = clamp(rect.midY, height / 2, imageHeight - height / 2)
            return PixelRect(x: sx > 0 ? anchorX : anchorX - width, y: midY - height / 2, width: width, height: height)
        }

        let sy = Double(handle.vertical)
        let minHeight = minWidth / aspect
        let anchorY = sy > 0 ? rect.y : rect.maxY
        let availableHeight = sy > 0 ? imageHeight - anchorY : anchorY
        var height = max((pointer.y - anchorY) * sy, 0)
        height = min(max(height, minHeight), availableHeight, imageWidth / aspect)
        let width = height * aspect
        let midX = clamp(rect.midX, width / 2, imageWidth - width / 2)
        return PixelRect(x: midX - width / 2, y: sy > 0 ? anchorY : anchorY - height, width: width, height: height)
    }

    private static func clamp(_ value: Double, _ lower: Double, _ upper: Double) -> Double {
        min(max(value, lower), max(lower, upper))
    }
}

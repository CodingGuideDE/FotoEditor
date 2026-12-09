import Foundation

/// Crop limits for a straightened photo. The photo is turned by the straighten angle around
/// its center inside a frame of the same size; the crop (a rect in that frame) must lie
/// completely on the turned photo, so the result never has empty corners.
///
/// All math runs in pixels of the frame with a top-left origin (y down); a positive angle turns
/// clockwise on screen, as in `GeometryAdjustments.straighten`.
public enum StraightenGeometry {
    /// Tolerance for "inside", in pixels, so rects computed here count as inside despite rounding.
    static let tolerance = 1e-6

    /// The largest factor (≥ 0) by which the rect can be scaled around `center` with half
    /// sizes `halfSize` so that all its corners lie on the turned photo. Negative when `center`
    /// itself is off the photo.
    static func maximumScale(
        center: (x: Double, y: Double), halfSize: (width: Double, height: Double), radians: Double,
        imageSize: CGSize
    ) -> Double {
        let (w, h) = (Double(imageSize.width) / 2, Double(imageSize.height) / 2)
        let (cosine, sine) = (cos(-radians), sin(-radians))
        // Into photo coordinates (relative to its center): rotate back by the angle.
        func back(_ x: Double, _ y: Double) -> (x: Double, y: Double) {
            (x * cosine - y * sine, x * sine + y * cosine)
        }
        let d = back(center.x - w, center.y - h)
        var scale = Double.infinity
        for (sx, sy) in [(1.0, 1.0), (1, -1), (-1, 1), (-1, -1)] {
            let v = back(sx * halfSize.width, sy * halfSize.height)
            // |d + s·v| ≤ half size, for s ≥ 0, per axis.
            for (offset, direction, limit) in [(d.x, v.x, w), (d.y, v.y, h)] where abs(direction) > 1e-12 {
                let bound = direction > 0 ? (limit - offset) / direction : (limit + offset) / -direction
                scale = min(scale, bound)
            }
            if abs(d.x) > w + tolerance || abs(d.y) > h + tolerance { return -1 }
        }
        return scale
    }

    /// `true` when every corner of `crop` lies on the photo turned by `degrees`.
    public static func contains(_ crop: NormalizedRect, degrees: Double, imageSize: CGSize) -> Bool {
        guard imageSize.width > 0, imageSize.height > 0 else { return true }
        let rect = crop.pixelRect(in: imageSize)
        let scale = maximumScale(
            center: (rect.midX, rect.midY), halfSize: (rect.width / 2, rect.height / 2),
            radians: degrees * .pi / 180, imageSize: imageSize)
        return scale >= 1 - 1e-9
    }

    /// `crop` shrunk around its own center (aspect ratio kept) until it lies on the photo turned
    /// by `degrees`. Never grows the rect. If its center is off the turned photo, the rect is
    /// centered on the photo instead. Used while straightening, from the crop the user had
    /// before, so turning back to 0° restores it.
    public static func fitted(_ crop: NormalizedRect, degrees: Double, imageSize: CGSize) -> NormalizedRect {
        guard imageSize.width > 0, imageSize.height > 0, degrees != 0 else { return crop }
        let rect = crop.pixelRect(in: imageSize)
        let half = (width: rect.width / 2, height: rect.height / 2)
        let radians = degrees * .pi / 180
        var center = (x: rect.midX, y: rect.midY)
        var scale = maximumScale(center: center, halfSize: half, radians: radians, imageSize: imageSize)
        if scale <= 0 {
            center = (Double(imageSize.width) / 2, Double(imageSize.height) / 2)
            scale = maximumScale(center: center, halfSize: half, radians: radians, imageSize: imageSize)
        }
        if scale >= 1, center == (rect.midX, rect.midY) { return crop }  // already on the photo
        // A hair smaller than the exact limit, so the result counts as inside despite rounding.
        scale = min(max(scale, 0), 1) * (1 - 1e-9)
        let width = rect.width * scale
        let height = rect.height * scale
        return NormalizedRect(
            pixelRect: PixelRect(x: center.x - width / 2, y: center.y - height / 2, width: width, height: height),
            in: imageSize)
    }

    /// The crop change from `valid` towards `candidate`, stopped where the box would leave the
    /// turned photo (e.g. a drag that runs into a corner). `valid` must lie on the photo.
    /// Interpolating between two rects of the same aspect ratio keeps that ratio.
    public static func limited(
        from valid: NormalizedRect, to candidate: NormalizedRect, degrees: Double, imageSize: CGSize
    ) -> NormalizedRect {
        guard degrees != 0, !contains(candidate, degrees: degrees, imageSize: imageSize) else { return candidate }
        guard contains(valid, degrees: degrees, imageSize: imageSize) else {
            return fitted(candidate, degrees: degrees, imageSize: imageSize)
        }
        func mix(_ t: Double) -> NormalizedRect {
            NormalizedRect(
                x: valid.x + (candidate.x - valid.x) * t, y: valid.y + (candidate.y - valid.y) * t,
                width: valid.width + (candidate.width - valid.width) * t,
                height: valid.height + (candidate.height - valid.height) * t)
        }
        var (inside, outside) = (0.0, 1.0)
        for _ in 0..<30 {
            let mid = (inside + outside) / 2
            if contains(mix(mid), degrees: degrees, imageSize: imageSize) { inside = mid } else { outside = mid }
        }
        return mix(inside)
    }
}

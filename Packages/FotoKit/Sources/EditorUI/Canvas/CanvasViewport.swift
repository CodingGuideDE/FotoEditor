import CoreGraphics

/// Zoom and pan of the canvas (PRODUCT_SPEC.md §9 "Zoom & Pan").
///
/// The canvas, the mask handles and the HSL pipette all map through `displayedRect`, so
/// whatever is drawn on top of the photo stays exactly on it at every zoom level.
public struct CanvasViewport: Equatable, Sendable {
    /// The whole photo fits the canvas (the default, `⌘0`).
    public static let fit = CanvasViewport()

    /// Each zoom step (`⌘+` / `⌘−`, the capsule buttons) multiplies or divides by this.
    static let zoomStep: CGFloat = 1.5
    /// Largest zoom, relative to the original's pixels (8 = 800 %).
    static let maximumPixelZoom: CGFloat = 8

    /// Size relative to "fit": 1 = fit, 2 = twice as large. Never below 1.
    public var magnification: CGFloat = 1
    /// The point of the photo (normalized, top-left origin) shown at the center of the canvas.
    public var center = CGPoint(x: 0.5, y: 0.5)

    public init(magnification: CGFloat = 1, center: CGPoint = CGPoint(x: 0.5, y: 0.5)) {
        self.magnification = magnification
        self.center = center
    }

    public var isFit: Bool { magnification <= 1.0001 }

    // MARK: Geometry

    /// Scale (view points per content unit) at which the content fits the view.
    static func fitScale(contentSize: CGSize, viewSize: CGSize) -> CGFloat {
        guard contentSize.width > 0, contentSize.height > 0 else { return 0 }
        return min(viewSize.width / contentSize.width, viewSize.height / contentSize.height)
    }

    /// Where the displayed content lies in the view (top-left origin), after zoom and pan.
    /// Pan is clamped here, so a stale viewport (e.g. after the crop changed) can never show
    /// empty space where the photo could be.
    ///
    /// `contentSize` only needs the right aspect ratio; any unit works (preview or original pixels).
    func displayedRect(contentSize: CGSize, viewSize: CGSize) -> CGRect {
        let scale = Self.fitScale(contentSize: contentSize, viewSize: viewSize) * max(magnification, 1)
        let size = CGSize(width: contentSize.width * scale, height: contentSize.height * scale)
        let center = clampedCenter(displayedSize: size, viewSize: viewSize)
        return CGRect(
            x: viewSize.width / 2 - center.x * size.width, y: viewSize.height / 2 - center.y * size.height,
            width: size.width, height: size.height)
    }

    /// Per axis: centered when the photo is smaller than the view, otherwise no gap at the edges.
    private func clampedCenter(displayedSize: CGSize, viewSize: CGSize) -> CGPoint {
        func clamp(_ value: CGFloat, displayed: CGFloat, view: CGFloat) -> CGFloat {
            guard displayed > view, displayed > 0 else { return 0.5 }
            let half = view / 2 / displayed
            return min(max(value, half), 1 - half)
        }
        return CGPoint(
            x: clamp(center.x, displayed: displayedSize.width, view: viewSize.width),
            y: clamp(center.y, displayed: displayedSize.height, view: viewSize.height))
    }

    /// The same viewport with its pan clamped (stored after every change, so panning back from an
    /// edge reacts immediately).
    func clamped(contentSize: CGSize, viewSize: CGSize) -> CanvasViewport {
        let rect = displayedRect(contentSize: contentSize, viewSize: viewSize)
        guard rect.width > 0, rect.height > 0 else { return .fit }
        return CanvasViewport(
            magnification: max(magnification, 1),
            center: CGPoint(
                x: (viewSize.width / 2 - rect.minX) / rect.width, y: (viewSize.height / 2 - rect.minY) / rect.height))
    }

    // MARK: Zoom levels

    /// Original pixels → screen pixels at "fit".
    static func fitPixelZoom(originalSize: CGSize, viewSize: CGSize, displayScale: CGFloat) -> CGFloat {
        fitScale(contentSize: originalSize, viewSize: viewSize) * displayScale
    }

    /// Zoom in percent of the original's pixels (100 % = one photo pixel per screen pixel).
    func pixelZoom(originalSize: CGSize, viewSize: CGSize, displayScale: CGFloat) -> CGFloat {
        Self.fitPixelZoom(originalSize: originalSize, viewSize: viewSize, displayScale: displayScale)
            * max(magnification, 1)
    }

    /// Magnification for a pixel zoom (1 = 100 %), never below "fit".
    static func magnification(
        forPixelZoom pixelZoom: CGFloat, originalSize: CGSize, viewSize: CGSize, displayScale: CGFloat
    ) -> CGFloat {
        let fit = fitPixelZoom(originalSize: originalSize, viewSize: viewSize, displayScale: displayScale)
        guard fit > 0 else { return 1 }
        return max(pixelZoom / fit, 1)
    }

    static func maximumMagnification(originalSize: CGSize, viewSize: CGSize, displayScale: CGFloat) -> CGFloat {
        magnification(
            forPixelZoom: maximumPixelZoom, originalSize: originalSize, viewSize: viewSize, displayScale: displayScale)
    }

    // MARK: Changes

    /// Zooms to `magnification` keeping the photo point under `anchor` (view point) in place,
    /// like pinching or ⌘-scrolling at the pointer.
    func zoomed(
        to magnification: CGFloat, anchor: CGPoint, contentSize: CGSize, viewSize: CGSize, maximum: CGFloat
    ) -> CanvasViewport {
        let old = displayedRect(contentSize: contentSize, viewSize: viewSize)
        guard old.width > 0, old.height > 0 else { return .fit }
        let target = min(max(magnification, 1), max(maximum, 1))
        // Photo point under the anchor, normalized.
        let point = CGPoint(x: (anchor.x - old.minX) / old.width, y: (anchor.y - old.minY) / old.height)
        let factor = target / max(self.magnification, 1)
        let newSize = CGSize(width: old.width * factor, height: old.height * factor)
        // Choose the center so `point` lands at `anchor` again.
        let center = CGPoint(
            x: point.x + (viewSize.width / 2 - anchor.x) / newSize.width,
            y: point.y + (viewSize.height / 2 - anchor.y) / newSize.height)
        return CanvasViewport(magnification: target, center: center).clamped(
            contentSize: contentSize, viewSize: viewSize)
    }

    /// Moves the photo with the pointer by `translation` view points.
    func panned(by translation: CGSize, contentSize: CGSize, viewSize: CGSize) -> CanvasViewport {
        let rect = displayedRect(contentSize: contentSize, viewSize: viewSize)
        guard rect.width > 0, rect.height > 0 else { return self }
        let moved = CanvasViewport(
            magnification: magnification,
            center: CGPoint(
                x: center.x - translation.width / rect.width, y: center.y - translation.height / rect.height))
        return moved.clamped(contentSize: contentSize, viewSize: viewSize)
    }
}

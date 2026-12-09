import CoreGraphics
import Foundation

/// Zoom and pan intents (PRODUCT_SPEC.md §9, DESIGN_GUIDELINES.md §6). Anchors and
/// translations are in canvas view points, top-left origin. Zoom is view state: not part of
/// the recipe, not undoable.
extension EditorSession {
    /// The crop tool shows the whole photo with its own box, so zoom is off there.
    public var canZoom: Bool { source != nil && !isCropping }

    /// Original pixel size of what the canvas shows: the crop, or the whole photo for the original.
    var zoomContentSize: CGSize {
        let photo = cropImageSize
        guard !isShowingOriginal else { return photo }
        let crop = recipe.geometry.crop
        return CGSize(width: photo.width * crop.width, height: photo.height * crop.height)
    }

    /// Current zoom in percent of the original's pixels (100 = one photo pixel per screen pixel).
    public var zoomPercent: Double {
        viewport.pixelZoom(originalSize: zoomContentSize, viewSize: canvasSize, displayScale: displayScale) * 100
    }

    private var maximumMagnification: CGFloat {
        CanvasViewport.maximumMagnification(
            originalSize: zoomContentSize, viewSize: canvasSize, displayScale: displayScale)
    }

    private var canvasCenter: CGPoint { CGPoint(x: canvasSize.width / 2, y: canvasSize.height / 2) }

    /// Reported by the editor view whenever the canvas or the screen changes.
    func updateCanvasMetrics(size: CGSize, displayScale: CGFloat) {
        if canvasSize != size { canvasSize = size }
        if self.displayScale != displayScale { self.displayScale = displayScale }
    }

    public func zoomIn(anchor: CGPoint? = nil) {
        zoom(by: CanvasViewport.zoomStep, anchor: anchor)
    }

    public func zoomOut(anchor: CGPoint? = nil) {
        zoom(by: 1 / CanvasViewport.zoomStep, anchor: anchor)
    }

    /// Multiplies the zoom (pinch, ⌘-scroll, buttons), keeping the photo point under `anchor` fixed.
    public func zoom(by factor: CGFloat, anchor: CGPoint? = nil) {
        guard canZoom, factor > 0 else { return }
        zoom(to: viewport.magnification * factor, anchor: anchor ?? canvasCenter)
    }

    /// `⌘0`: back to the whole photo (resets zoom and pan).
    public func zoomToFit() {
        viewport = .fit
    }

    /// `⌘1`: one photo pixel per screen pixel.
    public func zoomToActualPixels(anchor: CGPoint? = nil) {
        guard canZoom else { return }
        let target = CanvasViewport.magnification(
            forPixelZoom: 1, originalSize: zoomContentSize, viewSize: canvasSize, displayScale: displayScale)
        zoom(to: target, anchor: anchor ?? canvasCenter)
    }

    /// Double-click: fit ↔ 100 % at the clicked point.
    public func toggleZoom(at anchor: CGPoint) {
        if viewport.isFit {
            zoomToActualPixels(anchor: anchor)
        } else {
            zoomToFit()
        }
    }

    /// Moves the photo with the pointer (drag, space-drag, scrolling).
    public func pan(by translation: CGSize) {
        guard canZoom, !viewport.isFit else { return }
        viewport = viewport.panned(by: translation, contentSize: zoomContentSize, viewSize: canvasSize)
    }

    private func zoom(to magnification: CGFloat, anchor: CGPoint) {
        guard canZoom else { return }
        viewport = viewport.zoomed(
            to: magnification, anchor: anchor, contentSize: zoomContentSize, viewSize: canvasSize,
            maximum: maximumMagnification)
    }
}

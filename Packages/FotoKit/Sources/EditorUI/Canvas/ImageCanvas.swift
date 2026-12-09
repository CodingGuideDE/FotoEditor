import CoreImage
import DesignSystem
import MetalKit
import RenderEngine
import SwiftUI
import os

/// Displays a Core Image graph aspect-fit on a Metal-backed view.
///
/// The view only redraws when `image` changes (`enableSetNeedsDisplay`), and multiple
/// changes within one display frame collapse into a single draw – this is the
/// coalescing described in ARCHITECTURE.md §4.4.
///
/// When the crop tool is entered or left, the canvas zooms between the whole photo and the
/// cropped result (`cropZoom`). During that short animation it runs frame by frame and then
/// pauses again.
struct ImageCanvas: NSViewRepresentable {
    let image: CIImage?
    var cropZoom: CropZoom? = nil
    /// `true` while the crop tool shows the whole photo.
    var showsWholePhoto = false
    /// `false` with Reduce Motion: switch without zooming.
    var animatesCropZoom = true
    /// User zoom and pan (outside the crop tool, where it is always `.fit`).
    var viewport = CanvasViewport.fit
    /// Pinch, ⌘-scroll, scroll and space-drag over the canvas.
    var interaction: CanvasInteraction?
    /// Called once, when the GPU finished the first frame that shows an image.
    var onFirstImagePresented: (@MainActor @Sendable () -> Void)?

    func makeNSView(context: Context) -> CanvasMTKView {
        CanvasMTKView()
    }

    func updateNSView(_ view: CanvasMTKView, context: Context) {
        view.viewport = viewport
        view.eventMonitor.interaction = interaction
        view.onFirstImagePresented = onFirstImagePresented
        view.update(
            image: image, cropZoom: cropZoom, zoomTarget: showsWholePhoto ? 0 : 1, animated: animatesCropZoom)
    }
}

final class CanvasMTKView: MTKView {
    private static let signposter = OSSignposter(subsystem: "com.fotoeditor.app", category: "EditorUI")

    /// The image as passed in, to notice when a new one arrives.
    private var sourceImage: CIImage?
    /// `sourceImage` marked for caching.
    private var image: CIImage?
    /// `image` rendered once, for zoom and pan (`CanvasSnapshot`). Made when the viewport changes
    /// while the image stays the same; a new image (e.g. a slider move) drops it, so editing at a
    /// fixed zoom keeps rendering only the visible region.
    private var snapshot: CIImage?
    /// The viewport `image` was last drawn with; `nil` before its first draw.
    private var drawnViewport: CanvasViewport?
    private var cropZoom: CropZoom?
    var viewport = CanvasViewport.fit {
        didSet { if viewport != oldValue { needsDisplay = true } }
    }
    let eventMonitor = CanvasEventMonitor()
    var onFirstImagePresented: (@MainActor @Sendable () -> Void)?
    private var hasPresentedImage = false

    /// 0 = whole photo with the area outside the crop dimmed, 1 = crop fills the canvas.
    private var zoom: Double?
    private var zoomAnimation: (from: Double, to: Double, start: CFTimeInterval)?

    private let renderContext = RenderContext.shared

    init() {
        super.init(frame: .zero, device: RenderContext.shared.device)
        framebufferOnly = false  // Core Image writes into the drawable texture.
        colorPixelFormat = .rgba16Float
        colorspace = CGColorSpace(name: CGColorSpace.displayP3)
        isPaused = true
        enableSetNeedsDisplay = true
        autoResizeDrawable = true
        layer?.isOpaque = true
        eventMonitor.view = self
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window == nil {
            eventMonitor.remove()
        } else {
            eventMonitor.install()
        }
    }

    @available(*, unavailable)
    required init(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    func update(image: CIImage?, cropZoom: CropZoom?, zoomTarget: Double, animated: Bool) {
        if image !== sourceImage {
            sourceImage = image
            // Zoom and pan only move and scale the edited photo. Caching it as an intermediate
            // lets those frames reuse the rendered edit instead of running every stage again.
            self.image = image?.insertingIntermediate(cache: true)
            snapshot = nil
            drawnViewport = nil
        }
        self.cropZoom = cropZoom
        defer { needsDisplay = true }

        guard let current = zoom, cropZoom != nil else {
            // First image, no crop or showing the original: nothing to animate.
            zoom = zoomTarget
            stopZoomAnimation()
            return
        }
        let target = zoomAnimation?.to ?? current
        guard zoomTarget != target else { return }
        if animated {
            // Starts from the current position, so reversing mid-way doesn't jump.
            zoomAnimation = (current, zoomTarget, CACurrentMediaTime())
            enableSetNeedsDisplay = false
            isPaused = false
        } else {
            zoom = zoomTarget
            stopZoomAnimation()
        }
    }

    private func stopZoomAnimation() {
        guard zoomAnimation != nil || !isPaused else { return }
        zoomAnimation = nil
        isPaused = true
        enableSetNeedsDisplay = true
    }

    private func advanceZoomAnimation() {
        guard let animation = zoomAnimation else { return }
        let t = (CACurrentMediaTime() - animation.start) / DS.Motion.cropZoomDuration
        zoom = animation.from + (animation.to - animation.from) * DS.Motion.easeInOut(t)
        if t >= 1 {
            zoom = animation.to
            stopZoomAnimation()
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        let state = Self.signposter.beginInterval("preview.render")
        defer { Self.signposter.endInterval("preview.render", state) }

        advanceZoomAnimation()

        guard let drawable = currentDrawable,
            let commandBuffer = renderContext.commandQueue.makeCommandBuffer()
        else { return }

        let bounds = CGRect(origin: .zero, size: drawableSize)
        let background = CIImage(color: CIColor(cgColor: .canvasBackground)).cropped(to: bounds)
        let output: CIImage
        if zoomAnimation != nil, let cropZoom, let zoom {
            output = zoomFrame(cropZoom, zoom: zoom, in: bounds).composited(over: background)
        } else if let image {
            output = zoomed(displayed(image, commandBuffer: commandBuffer), in: bounds).composited(over: background)
        } else {
            output = background
        }

        let destination = CIRenderDestination(mtlTexture: drawable.texture, commandBuffer: commandBuffer)
        destination.colorSpace = colorspace
        do {
            try renderContext.ciContext.startTask(toRender: output, to: destination)
        } catch {
            Logger(subsystem: "com.fotoeditor.app", category: "EditorUI")
                .error("Canvas render failed: \(error.localizedDescription, privacy: .public)")
        }
        commandBuffer.present(drawable)
        if image != nil, !hasPresentedImage, let callback = onFirstImagePresented {
            hasPresentedImage = true
            commandBuffer.addCompletedHandler { _ in
                Task { @MainActor in callback() }
            }
        }
        commandBuffer.commit()
    }

    /// `image`, or its snapshot once zoom or pan moved it without the image changing.
    private func displayed(_ image: CIImage, commandBuffer: any MTLCommandBuffer) -> CIImage {
        defer { drawnViewport = viewport }
        if let snapshot { return snapshot }
        guard let drawnViewport, drawnViewport != viewport else { return image }
        snapshot = CanvasSnapshot.render(image, context: renderContext, commandBuffer: commandBuffer)
        return snapshot ?? image
    }

    /// Scales and moves `image` so that `visible` (in image coordinates) is aspect-fit and
    /// centered in `bounds`.
    private func fitted(_ image: CIImage, showing visible: CGRect, in bounds: CGRect) -> CIImage {
        guard visible.width > 0, visible.height > 0 else { return image }
        let scale = min(bounds.width / visible.width, bounds.height / visible.height)
        let offset = CGPoint(
            x: ((bounds.width - visible.width * scale) / 2).rounded(),
            y: ((bounds.height - visible.height * scale) / 2).rounded())
        return
            image
            .transformed(by: CGAffineTransform(translationX: -visible.minX, y: -visible.minY))
            .transformed(by: CGAffineTransform(scaleX: scale, y: scale))
            .transformed(by: CGAffineTransform(translationX: offset.x, y: offset.y))
    }

    /// Places `image` where `viewport` puts it. At `.fit` this is the same as `fitted(image, showing:
    /// image.extent, in:)`; the overlays map through the same `CanvasViewport.displayedRect`.
    private func zoomed(_ image: CIImage, in bounds: CGRect) -> CIImage {
        let extent = image.extent
        // `displayedRect` has a top-left origin; Core Image's is bottom-left.
        let rect = viewport.displayedRect(contentSize: extent.size, viewSize: bounds.size)
        guard extent.width > 0, rect.width > 0 else { return image }
        let scale = rect.width / extent.width
        return
            image
            .transformed(by: CGAffineTransform(translationX: -extent.minX, y: -extent.minY))
            .transformed(by: CGAffineTransform(scaleX: scale, y: scale))
            .transformed(
                by: CGAffineTransform(translationX: rect.minX.rounded(), y: (bounds.height - rect.maxY).rounded()))
    }

    /// One frame between the whole photo (`zoom` 0) and the crop filling the canvas (`zoom` 1).
    /// The area outside the crop starts with the crop overlay's dim and fades out while zooming in.
    private func zoomFrame(_ cropZoom: CropZoom, zoom: Double, in bounds: CGRect) -> CIImage {
        let whole = cropZoom.image.extent
        let crop = cropZoom.cropRect
        let z = CGFloat(zoom)
        func mix(_ a: CGFloat, _ b: CGFloat) -> CGFloat { a + (b - a) * z }
        let visible = CGRect(
            x: mix(whole.minX, crop.minX), y: mix(whole.minY, crop.minY),
            width: mix(whole.width, crop.width), height: mix(whole.height, crop.height))

        let dim = CIImage(color: CIColor(cgColor: .cropDim)).cropped(to: whole)
        let outside = dim.composited(over: cropZoom.image)
            .applyingFilter("CIColorMatrix", parameters: ["inputAVector": CIVector(x: 0, y: 0, z: 0, w: 1 - z)])
        let frame = cropZoom.image.cropped(to: crop).composited(over: outside)
        return fitted(frame, showing: visible, in: bounds)
    }
}

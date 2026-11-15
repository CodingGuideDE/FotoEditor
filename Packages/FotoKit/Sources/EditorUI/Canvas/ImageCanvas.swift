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
struct ImageCanvas: NSViewRepresentable {
    let image: CIImage?

    func makeNSView(context: Context) -> CanvasMTKView {
        CanvasMTKView()
    }

    func updateNSView(_ view: CanvasMTKView, context: Context) {
        view.image = image
    }
}

final class CanvasMTKView: MTKView {
    private static let signposter = OSSignposter(subsystem: "com.fotoeditor.app", category: "EditorUI")

    var image: CIImage? {
        didSet { needsDisplay = true }
    }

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
    }

    @available(*, unavailable)
    required init(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override func draw(_ dirtyRect: NSRect) {
        let state = Self.signposter.beginInterval("preview.render")
        defer { Self.signposter.endInterval("preview.render", state) }

        guard let drawable = currentDrawable,
            let commandBuffer = renderContext.commandQueue.makeCommandBuffer()
        else { return }

        let size = drawableSize
        let bounds = CGRect(origin: .zero, size: size)
        var output = CIImage(color: CIColor(cgColor: .canvasBackground)).cropped(to: bounds)

        if let image, image.extent.width > 0, image.extent.height > 0 {
            let extent = image.extent
            let scale = min(size.width / extent.width, size.height / extent.height)
            let fitted = image
                .transformed(by: CGAffineTransform(translationX: -extent.minX, y: -extent.minY))
                .transformed(by: CGAffineTransform(scaleX: scale, y: scale))
            let offset = CGPoint(
                x: ((size.width - extent.width * scale) / 2).rounded(),
                y: ((size.height - extent.height * scale) / 2).rounded())
            output = fitted.transformed(by: CGAffineTransform(translationX: offset.x, y: offset.y))
                .composited(over: output)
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
        commandBuffer.commit()
    }
}

import CoreGraphics
import CoreImage
import Foundation
import RenderEngine

/// What the zoom between library and editor needs from the editor (DESIGN_GUIDELINES.md §3.4):
/// where the photo lies in the window and a picture of the current edit.
extension EditorSession {
    /// Called by the editor view when the canvas moved or resized.
    func updateCanvasFrame(_ frame: CGRect) {
        if canvasFrame != frame { canvasFrame = frame }
    }

    /// Called by the canvas once the GPU finished its first frame with the photo.
    func photoWasPresented() {
        if !hasPresentedPhoto { hasPresentedPhoto = true }
    }

    /// Where the canvas shows the whole photo, in window coordinates. `nil` while there is no
    /// photo yet, while cropping, or while zoomed in (then the photo is not seen whole).
    public var photoFrame: CGRect? {
        guard canvasFrame.width > 0, canvasFrame.height > 0, !isCropping, viewport.isFit,
            let extent = displayImage?.extent, !extent.isEmpty, !extent.isInfinite
        else { return nil }
        return CanvasViewport.fit.displayedRect(contentSize: extent.size, viewSize: canvasFrame.size)
            .offsetBy(dx: canvasFrame.minX, dy: canvasFrame.minY)
    }

    /// The edited photo as the canvas shows it (without overlays), at most `maxPixelSize` on its
    /// long edge. Rendered off the main actor; the canvas' cached intermediate makes it fast.
    public func snapshot(maxPixelSize: CGFloat) async -> CGImage? {
        guard let source else { return nil }
        let edited = pipeline.apply(recipe, to: source.image, includeCrop: true, renderScale: renderScale)
        let extent = edited.extent
        guard !extent.isEmpty, !extent.isInfinite else { return nil }
        let scale = min(1, maxPixelSize / max(extent.width, extent.height))
        let scaled = edited.insertingIntermediate(cache: true)
            .transformed(by: CGAffineTransform(translationX: -extent.minX, y: -extent.minY))
            .transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        return await Self.renderSnapshot(scaled)
    }

    @concurrent
    private static func renderSnapshot(_ image: CIImage) async -> CGImage? {
        let extent = image.extent.integral
        guard let space = CGColorSpace(name: CGColorSpace.displayP3) else { return nil }
        return RenderContext.shared.ciContext.createCGImage(image, from: extent, format: .RGBA8, colorSpace: space)
    }
}

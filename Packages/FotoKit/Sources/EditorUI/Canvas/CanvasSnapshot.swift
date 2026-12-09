import CoreImage
import Metal
import RenderEngine

/// The edited photo rendered once into a GPU texture, so zoom and pan frames only scale and move
/// finished pixels.
///
/// Core Image's intermediate cache (`insertingIntermediate(cache:)`) only helps while exactly the
/// same region is drawn again: every zoom or pan step asks for a different region of the photo
/// and ran the whole edit again (12–45 ms per frame with detail and color edits). The snapshot
/// costs about one such frame and makes every following one a single resampling.
enum CanvasSnapshot {
    /// Largest texture side Metal allows on Apple Silicon.
    private static let maximumSide = 16_384

    /// Encodes the render of `image` into `commandBuffer` and returns an image reading the result,
    /// with the same extent. Use it only in work encoded after this into the same command buffer
    /// (or later ones on the same queue). `nil` for empty, infinite or too large images.
    static func render(
        _ image: CIImage, context: RenderContext, commandBuffer: any MTLCommandBuffer
    ) -> CIImage? {
        let extent = image.extent
        guard !extent.isInfinite, !extent.isEmpty else { return nil }
        let width = Int(extent.width.rounded(.up))
        let height = Int(extent.height.rounded(.up))
        guard width <= maximumSide, height <= maximumSide else { return nil }

        let descriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .rgba16Float, width: width, height: height, mipmapped: false)
        descriptor.usage = [.shaderRead, .shaderWrite, .renderTarget]
        descriptor.storageMode = .private
        guard let texture = context.device.makeTexture(descriptor: descriptor) else { return nil }

        // Stored in the working space (linear, half float), so nothing is clipped or converted twice.
        let destination = CIRenderDestination(mtlTexture: texture, commandBuffer: commandBuffer)
        destination.colorSpace = RenderContext.workingColorSpace
        let origin = CGAffineTransform(translationX: -extent.minX, y: -extent.minY)
        do {
            try context.ciContext.startTask(toRender: image.transformed(by: origin), to: destination)
        } catch {
            return nil
        }
        guard let snapshot = CIImage(mtlTexture: texture, options: [.colorSpace: RenderContext.workingColorSpace])
        else { return nil }
        return snapshot.transformed(by: CGAffineTransform(translationX: extent.minX, y: extent.minY)).cropped(
            to: extent)
    }
}

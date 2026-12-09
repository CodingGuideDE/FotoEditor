import CoreGraphics
import CoreImage
import EditModel

/// Applies a recipe to a small, already decoded image, e.g. a library thumbnail.
/// Runs off the main actor.
public enum ThumbnailRenderer {
    /// Output space for rendered thumbnails: wide enough for edited colors, tagged so
    /// the display converts correctly.
    private static let outputColorSpace = CGColorSpace(name: CGColorSpace.displayP3) ?? CGColorSpaceCreateDeviceRGB()

    /// `image` with `recipe` applied, or `image` itself when the recipe is neutral.
    /// Returns `nil` if rendering fails.
    ///
    /// `renderScale`: thumbnail pixels per original pixel, so sharpening and noise reduction radii
    /// match the full-size result. Callers that don't know the original size pass 1 (radii then
    /// look slightly too strong on the tiny image).
    @concurrent
    public static func render(_ image: CGImage, recipe: EditRecipe, renderScale: CGFloat = 1) async -> CGImage? {
        guard !recipe.isNeutral else { return image }
        let source = CIImage(cgImage: image)
        let pipeline = RenderPipeline()
        // Without detection the thumbnail still shows every other edit.
        try? await pipeline.prepareMasks(for: recipe, source: source, context: RenderContext.shared.ciContext)
        let edited = pipeline.apply(recipe, to: source, renderScale: renderScale)
        return RenderContext.shared.ciContext.createCGImage(
            edited, from: source.extent, format: .RGBA8, colorSpace: outputColorSpace)
    }
}

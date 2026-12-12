import CoreGraphics
import CoreImage
import EditModel
import Masking
import Synchronization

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
        let pipeline = RenderPipeline(maskRenderer: maskRenderer(for: image, needed: !recipe.masks.isEmpty))
        // Without detection the thumbnail still shows every other edit. Masks already computed
        // for this image are reused (see `maskRenderer(for:needed:)`).
        try? await pipeline.prepareMasks(for: recipe, source: source, context: RenderContext.shared.ciContext)
        let edited = pipeline.apply(recipe, to: source, renderScale: renderScale)
        // The edited extent, not the source's: a crop makes the result smaller, and rendering the
        // source's rect showed the cropped photo inside black bars of the old size.
        var extent = edited.extent.integral
        if extent.isEmpty || extent.isInfinite { extent = source.extent }
        return RenderContext.shared.ciContext.createCGImage(
            edited, from: extent, format: .RGBA8, colorSpace: outputColorSpace)
    }

    // MARK: Mask cache

    /// How many thumbnail images keep their computed masks. The 38 preset thumbnails share one
    /// image; the filmstrip and the library grid show a few dozen at a time.
    static let maskCacheCapacity = 48

    /// Mask renderers (with Vision's results, brush and lasso rasters) by thumbnail image, least
    /// recently used first. The image is kept alive by the entry, so its identity can't be reused
    /// by another image while the entry exists.
    private static let maskRenderers = Mutex<[(image: CGImage, renderer: MaskRenderer)]>([])

    /// The mask renderer for `image`, shared by every render of this exact image.
    ///
    /// Without it, each render built a new pipeline and ran Vision (subject detection and every
    /// clicked object) again: 38 times for the preset thumbnails and after every saved change for
    /// the filmstrip and library tiles. Those runs held Vision's single model and the Neural
    /// Engine, so masks in the editor appeared late. Results are keyed inside `MaskRenderer` by
    /// the detection and the exact clicks (not the feather), so a new click still runs Vision once.
    static func maskRenderer(for image: CGImage, needed: Bool) -> MaskRenderer {
        // Recipes without masks don't need a shared renderer; don't evict others for them.
        guard needed else { return MaskRenderer() }
        return maskRenderers.withLock { entries in
            if let index = entries.firstIndex(where: { $0.image === image }) {
                let entry = entries.remove(at: index)
                entries.append(entry)
                return entry.renderer
            }
            // Thumbnails are small: a few brush and lasso rasters per image are enough.
            let renderer = MaskRenderer(brushCacheCapacity: 4, lassoCacheCapacity: 4)
            entries.append((image, renderer))
            if entries.count > maskCacheCapacity { entries.removeFirst() }
            return renderer
        }
    }
}

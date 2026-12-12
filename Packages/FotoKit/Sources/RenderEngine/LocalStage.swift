import CoreImage
import CoreImage.CIFilterBuiltins
import EditModel
import Masking

/// Stage 10 (ARCHITECTURE.md §4.1): every enabled mask renders its own adjustments on top of
/// the globally edited image and is blended in through its mask, top to bottom.
struct LocalStage {
    let maskRenderer: MaskRenderer

    /// The global stages a mask's adjustments run through, in the main pipeline's order.
    /// Geometry belongs to the photo only. Detail and effects follow in `adjust`.
    static let adjustmentStages: [any RenderStage] = [
        WhiteBalanceStage(), LightStage(), ColorStage(), HSLStage(), CurvesStage(), ColorGradingStage(),
    ]

    func apply(to image: CIImage, recipe: EditRecipe, renderScale: CGFloat) -> CIImage {
        guard recipe.masks.contains(where: \.hasVisibleEffect) else { return image }
        // Masks refer to the whole photo; build them over it so they stay put when the crop changes.
        let photoExtent = Self.uncroppedExtent(of: image.extent, crop: recipe.geometry.crop)
        var result = image
        for mask in recipe.masks where mask.hasVisibleEffect {
            let maskImage = Self.framed(mask, recipe: recipe, frame: photoExtent, renderer: maskRenderer)
                .cropped(to: image.extent)
            let adjusted = Self.adjust(result, with: mask.adjustments.asRecipe, renderScale: renderScale)
            let blend = CIFilter.blendWithMask()
            blend.inputImage = adjusted
            blend.backgroundImage = result
            blend.maskImage = maskImage
            result = (blend.outputImage ?? result).cropped(to: image.extent)
        }
        return result
    }

    /// A mask's adjustments (as a recipe) applied to the whole image, before blending: the same
    /// stages as the photo, then its sharpening, noise reduction and effects.
    // SPEC: A mask's detail and effects run inside stage 10, i.e. before the photo's own
    // stages 11 and 12; they add to them. The vignette of a mask darkens the frame's edges
    // only where the mask is.
    static func adjust(_ image: CIImage, with adjustments: EditRecipe, renderScale: CGFloat) -> CIImage {
        let graded = adjustmentStages.reduce(image) { $1.apply(to: $0, recipe: adjustments) }
        let detailed = DetailStage.apply(to: graded, recipe: adjustments, renderScale: renderScale)
        return EffectsStage.apply(to: detailed, recipe: adjustments)
    }

    /// Masks are stored on the unturned photo: render one over the photo that belongs to
    /// `frame`, then turn, flip, correct and straighten it exactly like GeometryStage does.
    static func framed(
        _ mask: LocalAdjustmentMask, recipe: EditRecipe, frame: CGRect, renderer: MaskRenderer
    ) -> CIImage {
        let geometry = recipe.geometry
        let photo = RenderPipeline.photoExtent(forFrame: frame, geometry: geometry)
        let image = renderer.mask(for: mask, in: photo)
        guard geometry.changesFrame || geometry.straighten != 0 else { return image }
        return RenderPipeline.framed(image.cropped(to: photo), geometry: geometry)
    }

    /// Where the whole (uncropped) photo lies in the coordinates of the cropped image that
    /// GeometryStage produced. Inverse of the crop: the cropped extent is `crop` of the photo.
    /// Exact up to the half-pixel snapping of `RenderPipeline.cropRect`, which is invisible on masks.
    static func uncroppedExtent(of croppedExtent: CGRect, crop: NormalizedRect) -> CGRect {
        guard crop != .full, crop.width > 0, crop.height > 0 else { return croppedExtent }
        let width = croppedExtent.width / crop.width
        let height = croppedExtent.height / crop.height
        // Core Image's y axis points up; the crop's top-left origin becomes a bottom offset.
        return CGRect(
            x: croppedExtent.minX - crop.x * width, y: croppedExtent.minY - (1 - crop.maxY) * height,
            width: width, height: height)
    }
}

extension RenderPipeline {
    /// `mask` exactly as stage 10 applies it to `apply(recipe, to:)`'s result with `renderedExtent`
    /// (crop taken into account). Used for the mask overlay in the editor.
    public func maskImage(for mask: LocalAdjustmentMask, recipe: EditRecipe, renderedExtent: CGRect) -> CIImage {
        let photoExtent = LocalStage.uncroppedExtent(of: renderedExtent, crop: recipe.geometry.crop)
        return LocalStage.framed(mask, recipe: recipe, frame: photoExtent, renderer: maskRenderer)
            .cropped(to: renderedExtent)
    }
}

import CoreImage
import CoreImage.CIFilterBuiltins
import EditModel
import Masking

/// One step of the fixed render order (docs/ARCHITECTURE.md §4.1).
/// Stages are pure functions of the recipe and their input image.
protocol RenderStage: Sendable {
    func apply(to image: CIImage, recipe: EditRecipe) -> CIImage
}

/// Builds the Core Image graph for a recipe. Building the graph is cheap;
/// pixels are only computed when the result is rendered.
public struct RenderPipeline: Sendable {
    /// Shared with the editor's mask overlay, so both use the same brush raster cache.
    public let maskRenderer: MaskRenderer
    /// 10. Local adjustments. Not one of `globalStages`: masks can sharpen and denoise, which
    /// needs the render scale.
    private let local: LocalStage

    public init(maskRenderer: MaskRenderer = MaskRenderer()) {
        self.maskRenderer = maskRenderer
        local = LocalStage(maskRenderer: maskRenderer)
    }

    /// 2.–8. of the fixed order. 9. Look – M4. 11. Detail and 12. Effects run in `apply`,
    /// because they need the render scale.
    static let globalStages: [any RenderStage] = [
        // 1. Source is provided by the caller (decoded, oriented).
        GeometryStage(),
        WhiteBalanceStage(),
        LightStage(),
        ColorStage(),
        HSLStage(),
        CurvesStage(),
        ColorGradingStage(),
    ]

    /// Renders `recipe` on `source`.
    ///
    /// `includeCrop: false` shows the whole photo with all other edits; the crop tool uses it
    /// to draw the crop box over the uncropped image.
    ///
    /// `renderScale` is the size of `source` relative to the original (preview pixels per original
    /// pixel, 1 for export). Pixel radii of sharpening and noise reduction are scaled by it, so a
    /// downscaled preview looks like the full-size export.
    public func apply(
        _ recipe: EditRecipe, to source: CIImage, includeCrop: Bool = true, renderScale: CGFloat = 1
    ) -> CIImage {
        var recipe = recipe
        if !includeCrop {
            recipe.geometry.crop = .full
        }
        let edited = local.apply(to: global(recipe, to: source), recipe: recipe, renderScale: renderScale)
        let detailed = DetailStage.apply(to: edited, recipe: recipe, renderScale: renderScale)
        return EffectsStage.apply(to: detailed, recipe: recipe)
    }

    /// The image as it enters the HSL stage: everything before it applied, nothing after.
    /// The HSL pipette samples this, because picked color ranges are matched against it.
    public func hslInput(_ recipe: EditRecipe, to source: CIImage) -> CIImage {
        Self.globalStages.prefix { !($0 is HSLStage) }.reduce(source) { image, stage in
            stage.apply(to: image, recipe: recipe)
        }
    }

    /// The image as it enters the white balance stage (the source after geometry). The white
    /// balance pipette and auto white balance read this, so their result does not depend on the
    /// current white balance or any later edit.
    public func whiteBalanceInput(_ recipe: EditRecipe, to source: CIImage) -> CIImage {
        Self.globalStages.prefix { !($0 is WhiteBalanceStage) }.reduce(source) { image, stage in
            stage.apply(to: image, recipe: recipe)
        }
    }

    /// The image as the adjustments of mask `id` receive it in stage 10: all global stages and
    /// the masks above it applied, nothing after. The white balance pipette and auto white
    /// balance of a mask read this. `nil` if the recipe has no such mask.
    public func localInput(
        _ recipe: EditRecipe, mask id: UUID, to source: CIImage, renderScale: CGFloat = 1
    ) -> CIImage? {
        guard let index = recipe.masks.firstIndex(where: { $0.id == id }) else { return nil }
        var above = recipe
        above.masks = Array(recipe.masks.prefix(index))
        return local.apply(to: global(above, to: source), recipe: above, renderScale: renderScale)
    }

    /// The image as the HSL adjustments of mask `id` receive it: `localInput` with the mask's own
    /// white balance, light and color applied. The HSL pipette reads this while a mask is edited.
    public func localHSLInput(_ recipe: EditRecipe, mask id: UUID, to source: CIImage) -> CIImage? {
        guard let input = localInput(recipe, mask: id, to: source),
            let mask = recipe.masks.first(where: { $0.id == id })
        else { return nil }
        let adjustments = mask.adjustments.asRecipe
        return LocalStage.adjustmentStages.prefix { !($0 is HSLStage) }.reduce(input) { image, stage in
            stage.apply(to: image, recipe: adjustments)
        }
    }

    private func global(_ recipe: EditRecipe, to source: CIImage) -> CIImage {
        Self.globalStages.reduce(source) { image, stage in stage.apply(to: image, recipe: recipe) }
    }
}

// MARK: - Stages

struct GeometryStage: RenderStage {
    /// Turns, flips, perspective and straighten (`RenderPipeline.framed`), then crops to the
    /// normalized rect (top-left origin) of the frame and moves the result to the origin.
    ///
    /// The crop rect is snapped to whole pixels so preview and export never get a
    /// semi-transparent fractional edge row. When cropping a straightened photo, the photo is
    /// clamped before turning: the crop lies on the photo (StraightenGeometry), and the clamp
    /// fills the anti-aliased edge pixels the rounding may touch, so exports have no transparent
    /// corners. Without a crop (crop tool showing the whole frame) the corners stay transparent.
    func apply(to image: CIImage, recipe: EditRecipe) -> CIImage {
        let geometry = recipe.geometry
        guard !geometry.isNeutral else { return image }
        let result = RenderPipeline.framed(image, geometry: geometry, clampBeforeStraighten: geometry.crop != .full)
        let frame = RenderPipeline.frameExtent(for: image.extent, geometry: geometry)
        guard geometry.crop != .full, let rect = RenderPipeline.cropRect(for: geometry.crop, in: frame) else {
            return result
        }
        return result.cropped(to: rect).transformed(by: CGAffineTransform(translationX: -rect.minX, y: -rect.minY))
    }
}

extension RenderPipeline {
    /// The frame of a photo with `extent` (ARCHITECTURE.md §4.1, GeometryAdjustments): same
    /// origin, width and height swapped after an odd number of quarter turns.
    public static func frameExtent(for extent: CGRect, geometry: GeometryAdjustments) -> CGRect {
        CGRect(origin: extent.origin, size: geometry.frameSize(for: extent.size))
    }

    /// Inverse of `frameExtent`: where the unturned photo lies for a frame.
    public static func photoExtent(forFrame frame: CGRect, geometry: GeometryAdjustments) -> CGRect {
        CGRect(origin: frame.origin, size: geometry.frameSize(for: frame.size))
    }

    /// `image` (the unturned photo, or a mask on it) turned, flipped, perspective-corrected and
    /// straightened into its frame, cut to the frame. The same steps as `GeometryMapping`, so
    /// masks, the canvas and the photo stay on top of each other.
    ///
    /// `clampBeforeStraighten` extends the edge pixels before turning (see GeometryStage).
    public static func framed(
        _ image: CIImage, geometry: GeometryAdjustments, clampBeforeStraighten: Bool = false
    ) -> CIImage {
        let extent = image.extent
        guard !extent.isEmpty, !extent.isInfinite else { return image }
        let frame = frameExtent(for: extent, geometry: geometry)
        var result = image
        if geometry.normalizedQuarterTurns != 0 || geometry.flipHorizontal || geometry.flipVertical {
            result = result.transformed(by: orientationTransform(for: geometry, in: extent)).cropped(to: frame)
        }
        if let corners = ParameterMapping.perspectiveCorners(geometry, frameSize: frame.size) {
            // Core Image's y axis points up: the frame's top edge is at maxY.
            func vector(_ p: CGPoint) -> CGPoint {
                CGPoint(x: frame.minX + p.x, y: frame.maxY - p.y)
            }
            let filter = CIFilter.perspectiveTransform()
            filter.inputImage = result
            filter.topLeft = vector(corners.topLeft)
            filter.topRight = vector(corners.topRight)
            filter.bottomLeft = vector(corners.bottomLeft)
            filter.bottomRight = vector(corners.bottomRight)
            result = (filter.outputImage ?? result).cropped(to: frame)
        }
        if geometry.straighten != 0 {
            let source = clampBeforeStraighten ? result.clampedToExtent() : result
            result = source.transformed(by: straightenTransform(for: geometry, in: frame)).cropped(to: frame)
        }
        return result
    }

    /// Quarter turns and flips of `GeometryMapping` in Core Image coordinates (y up): maps the
    /// photo's `extent` onto its frame (same origin).
    static func orientationTransform(for geometry: GeometryAdjustments, in extent: CGRect) -> CGAffineTransform {
        let frame = frameExtent(for: extent, geometry: geometry)
        // y up → y down in the photo, the pixel transform, y down → y up in the frame.
        let toDown = CGAffineTransform(a: 1, b: 0, c: 0, d: -1, tx: 0, ty: extent.height)
        let toUp = CGAffineTransform(a: 1, b: 0, c: 0, d: -1, tx: 0, ty: frame.height)
        return CGAffineTransform(translationX: -extent.minX, y: -extent.minY)
            .concatenating(toDown)
            .concatenating(GeometryMapping.orientationTransform(geometry, imageSize: extent.size))
            .concatenating(toUp)
            .concatenating(CGAffineTransform(translationX: frame.minX, y: frame.minY))
    }
}

extension RenderPipeline {
    /// Turns content of `extent` (Core Image coordinates, y up) around the extent's center by the
    /// straighten angle, clockwise on screen. Identity for 0°. Shared by the geometry stage and
    /// the masks, so a mask turns exactly with the photo.
    public static func straightenTransform(
        for geometry: GeometryAdjustments, in extent: CGRect
    ) -> CGAffineTransform {
        let radians = ParameterMapping.straightenRadians(geometry)
        guard radians != 0 else { return .identity }
        // Clockwise on screen is a negative angle in Core Image's y-up space.
        return CGAffineTransform(translationX: -extent.midX, y: -extent.midY)
            .concatenating(CGAffineTransform(rotationAngle: -radians))
            .concatenating(CGAffineTransform(translationX: extent.midX, y: extent.midY))
    }

    /// The pixel rect (Core Image coordinates) that the geometry stage keeps of an image with
    /// `extent`. `nil` when the extent is unusable or the crop misses it.
    ///
    /// Shared with the canvas so its crop zoom lands exactly on the rendered result.
    public static func cropRect(for crop: NormalizedRect, in extent: CGRect) -> CGRect? {
        guard !extent.isEmpty, !extent.isInfinite else { return nil }
        // Core Image's origin is bottom-left; the recipe's is top-left.
        let minX = (extent.minX + crop.x * extent.width).rounded()
        let maxX = (extent.minX + crop.maxX * extent.width).rounded()
        let minY = (extent.maxY - crop.maxY * extent.height).rounded()
        let maxY = (extent.maxY - crop.y * extent.height).rounded()
        let rect = CGRect(x: minX, y: minY, width: max(maxX - minX, 1), height: max(maxY - minY, 1))
            .intersection(extent)
        return rect.isEmpty ? nil : rect
    }
}

struct WhiteBalanceStage: RenderStage {
    // TODO(M1): for RAW, apply white balance in CIRAWFilter (neutralTemperature/neutralTint) instead.
    func apply(to image: CIImage, recipe: EditRecipe) -> CIImage {
        guard !recipe.color.isWhiteBalanceNeutral else { return image }
        let wb = ParameterMapping.whiteBalance(recipe.color)
        let filter = CIFilter.temperatureAndTint()
        filter.inputImage = image
        filter.neutral = CIVector(x: ParameterMapping.WhiteBalance.referenceTemperature, y: 0)
        filter.targetNeutral = CIVector(x: wb.targetTemperature, y: wb.targetTint)
        return filter.outputImage ?? image
    }
}

struct LightStage: RenderStage {
    func apply(to image: CIImage, recipe: EditRecipe) -> CIImage {
        guard !recipe.light.isNeutral else { return image }
        let tone = ParameterMapping.tone(recipe.light)
        var result = image
        if tone.exposureEV != 0 {
            let exposure = CIFilter.exposureAdjust()
            exposure.inputImage = result
            exposure.ev = Float(tone.exposureEV)
            result = exposure.outputImage ?? result
        }
        let toneIsNeutral = [tone.contrast, tone.highlights, tone.shadows, tone.whites, tone.blacks].allSatisfy {
            $0 == 0
        }
        if !toneIsNeutral {
            result = ToneKernel.apply(tone, to: result)
        }
        return result
    }
}

struct ColorStage: RenderStage {
    func apply(to image: CIImage, recipe: EditRecipe) -> CIImage {
        var result = image
        let color = ParameterMapping.color(recipe.color)
        if color.vibranceAmount != 0 || color.saturation != 1 {
            // Own OKLab kernel instead of CIVibrance/CIColorControls: those change brightness
            // (CIVibrance) or clip saturated colours into negative channels (CIColorControls).
            result = ColorKernel.apply(color, to: result)
        }
        return result
    }
}

/// Second half of stage 6: HSL bands and picked color ranges, after vibrance and saturation
/// (ARCHITECTURE.md §4.1).
struct HSLStage: RenderStage {
    func apply(to image: CIImage, recipe: EditRecipe) -> CIImage {
        let hsl = ParameterMapping.hsl(recipe.hsl)
        let shifted = hsl.isNeutral ? image : HSLKernel.apply(hsl, to: image)
        return HSLKernel.applyVariance(hsl, to: shifted)
    }
}

struct ColorGradingStage: RenderStage {
    func apply(to image: CIImage, recipe: EditRecipe) -> CIImage {
        guard recipe.colorGrading.hasVisibleEffect else { return image }
        return ColorGradingKernel.apply(ParameterMapping.grading(recipe.colorGrading), to: image)
    }
}

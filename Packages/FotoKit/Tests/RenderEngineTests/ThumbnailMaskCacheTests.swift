import CoreGraphics
import CoreImage
import EditModel
import Foundation
import Masking
import Testing

@testable import RenderEngine

/// Thumbnails reuse masks computed for the same image (ThumbnailRenderer.maskRenderer), so
/// Vision runs once per image instead of on every render (preset thumbnails, filmstrip).
struct ThumbnailMaskCacheTests {
    private func image() throws -> CGImage {
        let color = try #require(
            CIColor(red: 0.5, green: 0.3, blue: 0.2, alpha: 1, colorSpace: RenderContext.workingColorSpace))
        let ci = CIImage(color: color).cropped(to: CGRect(x: 0, y: 0, width: 64, height: 48))
        return try #require(RenderContext.shared.ciContext.createCGImage(ci, from: ci.extent))
    }

    private func subjectRecipe() -> EditRecipe {
        var mask = LocalAdjustmentMask(
            name: "M", components: [MaskComponent(kind: .subject(SubjectMask(target: .subject)))])
        mask.adjustments[.exposure] = 1
        var recipe = EditRecipe()
        recipe.masks = [mask]
        return recipe
    }

    @Test func detectionRunsOncePerImage() async throws {
        let image = try image()
        let recipe = subjectRecipe()
        _ = await ThumbnailRenderer.render(image, recipe: recipe)
        let renderer = ThumbnailRenderer.maskRenderer(for: image, needed: true)
        // The first render stored Vision's result for this image; the next one finds nothing missing.
        #expect(renderer.missingDetections(for: recipe).isEmpty)
        // A preset on top (another recipe, same masks) needs no detection either.
        var withPreset = recipe
        withPreset[.contrast] = 40
        #expect(renderer.missingDetections(for: withPreset).isEmpty)
    }

    @Test func otherImagesGetTheirOwnMasks() throws {
        let first = try image()
        let second = try image()
        let a = ThumbnailRenderer.maskRenderer(for: first, needed: true)
        a.setSegmentation(SubjectSegmentation())
        #expect(ThumbnailRenderer.maskRenderer(for: second, needed: true).segmentation == nil)
        #expect(ThumbnailRenderer.maskRenderer(for: first, needed: true).segmentation != nil)
    }
}

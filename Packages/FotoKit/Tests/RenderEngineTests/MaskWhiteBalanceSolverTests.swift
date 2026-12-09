import CoreImage
import EditModel
import Foundation
import Testing

@testable import MediaIO
@testable import RenderEngine

/// White balance pipette and auto of a mask: measured on the image the mask receives, and the
/// result makes the masked area neutral as the pipeline renders it.
struct MaskWhiteBalanceSolverTests {
    private let space = RenderContext.workingColorSpace
    private let pipeline = RenderPipeline()

    private func rgb(_ image: CIImage, x: CGFloat, y: CGFloat) -> SIMD3<Double> {
        var values = [Float](repeating: 0, count: 4)
        RenderContext.shared.ciContext.render(
            image, toBitmap: &values, rowBytes: 16, bounds: CGRect(x: x, y: y, width: 1, height: 1), format: .RGBAf,
            colorSpace: space)
        return SIMD3(Double(values[0]), Double(values[1]), Double(values[2]))
    }

    private func patch(_ red: Double, _ green: Double, _ blue: Double, in rect: CGRect) throws -> CIImage {
        let color = try #require(CIColor(red: red, green: green, blue: blue, alpha: 1, colorSpace: space))
        return CIImage(color: color).cropped(to: rect)
    }

    private func source(_ image: CIImage) -> DecodedImage {
        DecodedImage(image: image, isRAW: false, originalPixelSize: image.extent.size, contentType: .jpeg)
    }

    private func cast(_ color: SIMD3<Double>) -> Double {
        max(abs(color.x / color.y - 1), abs(color.z / color.y - 1))
    }

    /// Hard-edged ellipse; radius 2 covers the whole photo.
    private func radialMask(
        x: Double = 0.5, radius: Double = 2, adjustments: LocalAdjustments = LocalAdjustments()
    ) -> LocalAdjustmentMask {
        LocalAdjustmentMask(
            name: "Mask",
            components: [
                MaskComponent(
                    kind: .radialGradient(
                        RadialGradientMask(
                            center: NormalizedPoint(x: x, y: 0.5), radiusX: radius, radiusY: radius * 2, feather: 0)))
            ], adjustments: adjustments)
    }

    @Test func pipetteNeutralizesOnTopOfTheGlobalEdit() async throws {
        let image = try patch(0.45, 0.4, 0.35, in: CGRect(x: 0, y: 0, width: 40, height: 40))
        var recipe = EditRecipe()
        recipe.color.temperature = 25  // warmer still
        recipe.masks = [radialMask()]
        let id = recipe.masks[0].id
        let result = try #require(
            await WhiteBalanceSolver.picked(
                mask: id, recipe: recipe, source: source(image), pipeline: pipeline, at: CGPoint(x: 20, y: 20)))
        #expect(result.temperature < 0, "the warm area is cooled locally")
        recipe.masks[0].adjustments[.temperature] = result.temperature
        recipe.masks[0].adjustments[.tint] = result.tint
        let out = rgb(pipeline.apply(recipe, to: image), x: 20, y: 20)
        #expect(cast(out) < 0.01, "\(result) → \(out)")
        #expect(recipe.color.temperature == 25, "global white balance is untouched")
    }

    @Test func autoOnlyLooksAtTheMaskedArea() async throws {
        // Left half warm, right half cool; the mask covers only the left half.
        let warm = try patch(0.5, 0.4, 0.3, in: CGRect(x: 0, y: 0, width: 40, height: 40))
        let cool = try patch(0.3, 0.4, 0.55, in: CGRect(x: 40, y: 0, width: 40, height: 40))
        let image = warm.composited(over: cool)
        var recipe = EditRecipe()
        recipe.masks = [radialMask(x: 0.25, radius: 0.24)]
        let id = recipe.masks[0].id
        let result = try #require(
            await WhiteBalanceSolver.auto(mask: id, recipe: recipe, source: source(image), pipeline: pipeline))
        #expect(result.temperature < 0, "the masked warm half is cooled, the cool half is ignored")

        recipe.masks[0].adjustments[.temperature] = result.temperature
        recipe.masks[0].adjustments[.tint] = result.tint
        #expect(cast(rgb(pipeline.apply(recipe, to: image), x: 20, y: 20)) < 0.02)
    }

    @Test func localInputIncludesTheMasksAbove() throws {
        let image = try patch(0.4, 0.4, 0.4, in: CGRect(x: 0, y: 0, width: 20, height: 20))
        var brighter = LocalAdjustments()
        brighter[.exposure] = 1
        var recipe = EditRecipe()
        recipe.masks = [radialMask(adjustments: brighter), radialMask()]
        let below = try #require(pipeline.localInput(recipe, mask: recipe.masks[1].id, to: image))
        let first = try #require(pipeline.localInput(recipe, mask: recipe.masks[0].id, to: image))
        #expect(rgb(below, x: 10, y: 10).y > rgb(first, x: 10, y: 10).y * 1.5)
        #expect(pipeline.localInput(recipe, mask: UUID(), to: image) == nil)
    }
}

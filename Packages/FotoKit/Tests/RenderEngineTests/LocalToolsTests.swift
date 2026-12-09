import CoreImage
import EditModel
import Foundation
import Testing

@testable import RenderEngine

/// Schema 16: HSL, curves, detail and effects of a mask reach the render stages and stay inside
/// the mask.
struct LocalToolsTests {
    private let space = RenderContext.workingColorSpace
    private let pipeline = RenderPipeline()
    private let extent = CGRect(x: 0, y: 0, width: 100, height: 100)

    private func solid(_ r: Double, _ g: Double, _ b: Double) throws -> CIImage {
        let color = try #require(CIColor(red: r, green: g, blue: b, alpha: 1, colorSpace: space))
        return CIImage(color: color).cropped(to: extent)
    }

    private func pixel(_ image: CIImage, x: Double, y: Double) -> SIMD3<Float> {
        var values = [Float](repeating: 0, count: 4)
        RenderContext.shared.ciContext.render(
            image, toBitmap: &values, rowBytes: 16,
            bounds: CGRect(x: (x * 100).rounded(.down), y: ((1 - y) * 100).rounded(.down), width: 1, height: 1),
            format: .RGBAf, colorSpace: space)
        return SIMD3(values[0], values[1], values[2])
    }

    /// A hard radial mask in the middle with `configure`d adjustments.
    private func recipe(_ configure: (inout EditRecipe) -> Void) -> EditRecipe {
        var adjustments = EditRecipe()
        configure(&adjustments)
        let mask = LocalAdjustmentMask(
            name: "M", components: [MaskComponent(kind: .radialGradient(RadialGradientMask(feather: 0)))],
            adjustments: LocalAdjustments(adjustments))
        var recipe = EditRecipe()
        recipe.masks = [mask]
        return recipe
    }

    @Test func hslDesaturatesOnlyInsideTheMask() throws {
        let source = try solid(0.5, 0.05, 0.05)
        let edited = pipeline.apply(recipe { $0[.hsl(.red, .saturation)] = -100 }, to: source)
        let inside = pixel(edited, x: 0.5, y: 0.5)
        let outside = pixel(edited, x: 0.02, y: 0.02)
        #expect(inside.x - inside.y < 0.1, "red is (nearly) grey inside")
        #expect(outside.x - outside.y > 0.4, "still red outside")
    }

    @Test func curvesBrightenOnlyInsideTheMask() throws {
        let source = try solid(0.2, 0.2, 0.2)
        let edited = pipeline.apply(
            recipe { $0.curves.rgb = [CurvePoint(x: 0, y: 0.3), CurvePoint(x: 1, y: 1)] }, to: source)
        #expect(pixel(edited, x: 0.5, y: 0.5).x > 0.25)
        #expect(abs(pixel(edited, x: 0.02, y: 0.02).x - 0.2) < 0.001)
    }

    @Test func fadeLiftsBlacksOnlyInsideTheMask() throws {
        let source = try solid(0, 0, 0)
        let edited = pipeline.apply(recipe { $0[.fade] = 100 }, to: source)
        #expect(pixel(edited, x: 0.5, y: 0.5).x > 0.005)
        #expect(pixel(edited, x: 0.02, y: 0.02).x < 0.0001)
    }

    @Test func detailOfAMaskRenders() throws {
        let source = try solid(0.3, 0.3, 0.3)
        let edited = pipeline.apply(
            recipe {
                $0[.sharpenAmount] = 100
                $0[.noiseReductionLuminance] = 50
            }, to: source, renderScale: 0.5)
        // A flat area stays flat; the point is that the mask's detail runs without breaking it.
        #expect(abs(pixel(edited, x: 0.5, y: 0.5).x - 0.3) < 0.01)
        #expect(edited.extent == extent)
    }

    @Test func pipetteReadsTheColorEnteringTheMasksHSL() throws {
        let source = try solid(0.2, 0.2, 0.2)
        let brighter = recipe { $0[.exposure] = 1 }
        let id = try #require(brighter.masks.first).id
        let input = try #require(pipeline.localHSLInput(brighter, mask: id, to: source))
        // The mask's own exposure is applied before its HSL (over the whole frame, before blending).
        #expect(pixel(input, x: 0.02, y: 0.02).x > 0.35)
        #expect(pipeline.localHSLInput(brighter, mask: UUID(), to: source) == nil)
    }
}

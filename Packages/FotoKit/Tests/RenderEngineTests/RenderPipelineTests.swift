import CoreImage
import EditModel
import Testing

@testable import RenderEngine

struct RenderPipelineTests {
    private let space = RenderContext.workingColorSpace
    private let pipeline = RenderPipeline()

    /// Solid linear color patch.
    private func patch(_ r: Double, _ g: Double, _ b: Double) throws -> CIImage {
        let color = try #require(CIColor(red: r, green: g, blue: b, alpha: 1, colorSpace: space))
        return CIImage(color: color).cropped(to: CGRect(x: 0, y: 0, width: 4, height: 4))
    }

    /// Renders the center pixel as linear RGB floats.
    private func pixel(_ image: CIImage) -> SIMD3<Float> {
        var values = [Float](repeating: 0, count: 4)
        RenderContext.shared.ciContext.render(
            image, toBitmap: &values, rowBytes: 16, bounds: CGRect(x: 1, y: 1, width: 1, height: 1),
            format: .RGBAf, colorSpace: space)
        return SIMD3(values[0], values[1], values[2])
    }

    private func render(_ recipe: EditRecipe, _ r: Double, _ g: Double, _ b: Double) throws -> SIMD3<Float> {
        pixel(pipeline.apply(recipe, to: try patch(r, g, b)))
    }

    @Test func kernelsCompile() {
        #expect(KernelLibrary.availableKernelNames.contains("fotoTone"))
        #expect(ToneKernel.kernel != nil)
    }

    @Test func neutralRecipeIsIdentity() throws {
        let out = try render(EditRecipe(), 0.18, 0.4, 0.7)
        #expect(abs(out.x - 0.18) < 0.002)
        #expect(abs(out.y - 0.4) < 0.002)
        #expect(abs(out.z - 0.7) < 0.002)
    }

    @Test func exposurePlusOneDoublesLinearValues() throws {
        var recipe = EditRecipe()
        recipe[.exposure] = 1
        let out = try render(recipe, 0.1, 0.2, 0.3)
        #expect(abs(out.x - 0.2) < 0.003)
        #expect(abs(out.z - 0.6) < 0.003)
    }

    @Test func toneKernelWithZeroParametersIsIdentity() throws {
        let tone = ParameterMapping.Tone(exposureEV: 0, contrast: 0, highlights: 0, shadows: 0, whites: 0, blacks: 0)
        let out = pixel(ToneKernel.apply(tone, to: try patch(0.18, 0.4, 0.7)))
        #expect(abs(out.x - 0.18) < 0.002)
        #expect(abs(out.z - 0.7) < 0.002)
    }

    @Test func shadowsLiftDarkTones() throws {
        var recipe = EditRecipe()
        recipe[.shadows] = 100
        let out = try render(recipe, 0.05, 0.05, 0.05)
        #expect(out.x > 0.06)
        // Pure black stays black.
        #expect(try render(recipe, 0, 0, 0).x < 0.001)
    }

    @Test func highlightsDarkenBrightTones() throws {
        var recipe = EditRecipe()
        recipe[.highlights] = -100
        #expect(try render(recipe, 0.5, 0.5, 0.5).x < 0.49)
    }

    @Test func contrastSpreadsTones() throws {
        var recipe = EditRecipe()
        recipe[.contrast] = 100
        #expect(try render(recipe, 0.05, 0.05, 0.05).x < 0.05)
        #expect(try render(recipe, 0.6, 0.6, 0.6).x > 0.6)
    }

    @Test func tonePreservesHue() throws {
        var recipe = EditRecipe()
        recipe[.shadows] = 80
        let input = SIMD3<Float>(0.1, 0.05, 0.02)
        let out = try render(recipe, 0.1, 0.05, 0.02)
        // Channel ratios stay (approximately) the same.
        #expect(abs(out.x / out.y - input.x / input.y) < 0.05)
    }

    @Test func positiveTemperatureWarms() throws {
        var recipe = EditRecipe()
        recipe[.temperature] = 50
        let out = try render(recipe, 0.3, 0.3, 0.3)
        #expect(out.x > out.z)
    }

    @Test func positiveTintAddsMagenta() throws {
        var recipe = EditRecipe()
        recipe[.tint] = 50
        let out = try render(recipe, 0.3, 0.3, 0.3)
        #expect(out.y < out.x && out.y < out.z)
    }

    @Test func saturationMinus100IsGray() throws {
        var recipe = EditRecipe()
        recipe[.saturation] = -100
        let out = try render(recipe, 0.6, 0.2, 0.1)
        #expect(abs(out.x - out.y) < 0.002 && abs(out.y - out.z) < 0.002)
    }
}

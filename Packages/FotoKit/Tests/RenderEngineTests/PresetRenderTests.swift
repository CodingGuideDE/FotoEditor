import CoreImage
import EditModel
import Foundation
import Testing

@testable import RenderEngine

struct PresetRenderTests {
    private let space = RenderContext.workingColorSpace
    private let pipeline = RenderPipeline()

    private func render(_ recipe: EditRecipe, _ r: Double, _ g: Double, _ b: Double) throws -> SIMD3<Float> {
        let color = try #require(CIColor(red: r, green: g, blue: b, alpha: 1, colorSpace: space))
        let image = pipeline.apply(
            recipe, to: CIImage(color: color).cropped(to: CGRect(x: 0, y: 0, width: 4, height: 4)))
        var values = [Float](repeating: 0, count: 4)
        RenderContext.shared.ciContext.render(
            image, toBitmap: &values, rowBytes: 16, bounds: CGRect(x: 1, y: 1, width: 1, height: 1), format: .RGBAf,
            colorSpace: space)
        return SIMD3(values[0], values[1], values[2])
    }

    private func preset(_ id: String) throws -> Preset {
        try #require(BuiltInPresets.preset(id: id))
    }

    @Test func blackAndWhiteIsGrey() throws {
        let recipe = EditRecipe().applying(try preset("bw.neutral"), intensity: 100)
        let out = try render(recipe, 0.5, 0.2, 0.05)
        #expect(abs(out.x - out.y) < 0.01 && abs(out.y - out.z) < 0.01)
    }

    @Test func redFilterLightensRedAndDarkensBlue() throws {
        let neutral = EditRecipe().applying(try preset("bw.neutral"), intensity: 100)
        let filtered = EditRecipe().applying(try preset("bw.redFilter"), intensity: 100)
        let red = (0.5, 0.06, 0.04)
        let blue = (0.04, 0.08, 0.5)
        #expect(try render(filtered, red.0, red.1, red.2).y > render(neutral, red.0, red.1, red.2).y)
        #expect(try render(filtered, blue.0, blue.1, blue.2).y < render(neutral, blue.0, blue.1, blue.2).y)
    }

    @Test func halfIntensityLiesBetween() throws {
        let warm = try preset("warm.goldenHour")
        let grey = (0.18, 0.18, 0.18)
        let none = try render(EditRecipe(), grey.0, grey.1, grey.2)
        let half = try render(EditRecipe().applying(warm, intensity: 50), grey.0, grey.1, grey.2)
        let full = try render(EditRecipe().applying(warm, intensity: 100), grey.0, grey.1, grey.2)
        // Warmer = more red than blue; half way in between.
        let warmth = { (pixel: SIMD3<Float>) in pixel.x - pixel.z }
        #expect(warmth(none) < warmth(half) && warmth(half) < warmth(full))
    }

    @Test(arguments: BuiltInPresets.all.map(\.id))
    func everyPresetRendersValidPixels(id: String) throws {
        let recipe = EditRecipe().applying(try preset(id), intensity: 150)
        for patch in [(0.18, 0.18, 0.18), (0.6, 0.25, 0.1), (0.05, 0.2, 0.55), (0.9, 0.9, 0.85)] {
            let out = try render(recipe, patch.0, patch.1, patch.2)
            #expect(out.x.isFinite && out.y.isFinite && out.z.isFinite)
            #expect(min(out.x, out.y, out.z) > -0.01, "\(id) produced negative channels")
        }
    }
}

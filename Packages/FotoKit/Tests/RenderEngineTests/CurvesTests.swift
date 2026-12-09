import CoreImage
import EditModel
import Foundation
import Testing

@testable import RenderEngine

/// Curves stage (Shaders/Curves.metal) on solid color patches in the linear working space.
struct CurvesTests {
    private let space = RenderContext.workingColorSpace
    private let pipeline = RenderPipeline()

    private func render(_ recipe: EditRecipe, _ r: Double, _ g: Double, _ b: Double) throws -> SIMD3<Float> {
        let color = try #require(CIColor(red: r, green: g, blue: b, alpha: 1, colorSpace: space))
        let image = pipeline.apply(
            recipe, to: CIImage(color: color).cropped(to: CGRect(x: 0, y: 0, width: 4, height: 4)))
        var values = [Float](repeating: 0, count: 4)
        RenderContext.shared.ciContext.render(
            image, toBitmap: &values, rowBytes: 16, bounds: CGRect(x: 1, y: 1, width: 1, height: 1),
            format: .RGBAf, colorSpace: space)
        return SIMD3(values[0], values[1], values[2])
    }

    private func points(_ pairs: [(Double, Double)]) -> [CurvePoint] {
        pairs.map { CurvePoint(x: $0.0, y: $0.1) }
    }

    private func chroma(_ c: SIMD3<Float>) -> Double {
        let lab = OKLab.fromLinearSRGB(Double(c.x), Double(c.y), Double(c.z))
        return (lab.a * lab.a + lab.b * lab.b).squareRoot()
    }

    private func lightness(_ c: SIMD3<Float>) -> Double {
        OKLab.fromLinearSRGB(Double(c.x), Double(c.y), Double(c.z)).l
    }

    @Test func kernelCompiles() {
        #expect(CurvesKernel.kernel != nil)
    }

    /// The kernel reads tone curves from y = 0 and color curves from y = 1 (Core Image
    /// coordinates, bottom-up), while bitmap rows run top-down.
    @Test func lookupImageRowsMatchKernel() {
        var curves = CurveAdjustments()
        curves.rgb = points([(0, 0.25), (1, 1)])
        curves.hueVsSaturation = points([(0.5, 0)])
        let lut = CurvesKernel.lookupImage(ParameterMapping.curves(curves))
        func value(row: Int) -> [Float] {
            var values = [Float](repeating: 0, count: 4)
            RenderContext.shared.ciContext.render(
                lut, toBitmap: &values, rowBytes: 16, bounds: CGRect(x: 0, y: row, width: 1, height: 1),
                format: .RGBAf, colorSpace: nil)
            return values
        }
        #expect(abs(value(row: 0)[0] - 0.25) < 1e-3)  // tone: rgb(0) = 0.25
        #expect(abs(value(row: 1)[1]) < 1e-3)  // color: hue vs saturation = 0
    }

    @Test func neutralPointsLeaveImageUnchanged() throws {
        var recipe = EditRecipe()
        recipe.curves.rgb = points([(0, 0), (0.5, 0.5), (1, 1)])
        let out = try render(recipe, 0.3, 0.2, 0.1)
        #expect(abs(out.x - 0.3) < 1e-4 && abs(out.y - 0.2) < 1e-4 && abs(out.z - 0.1) < 1e-4)
    }

    @Test func rgbCurveActsOnEncodedBrightness() throws {
        var recipe = EditRecipe()
        // Middle grey (sRGB-encoded 0.5 ≈ linear 0.214) is lifted to encoded 0.6 ≈ linear 0.319.
        recipe.curves.rgb = points([(0, 0), (0.5, 0.6), (1, 1)])
        let out = try render(recipe, 0.214, 0.214, 0.214)
        #expect(abs(out.x - 0.319) < 0.005)
        #expect(out.x == out.y && out.y == out.z)  // grey stays grey
    }

    @Test func channelCurveChangesOnlyItsChannel() throws {
        var recipe = EditRecipe()
        recipe.curves.blue = points([(0, 0), (0.5, 0.3), (1, 1)])
        let out = try render(recipe, 0.214, 0.214, 0.214)
        #expect(abs(out.x - 0.214) < 0.002 && abs(out.y - 0.214) < 0.002)
        #expect(out.z < 0.12)
    }

    @Test func toneCurveDoesNotClipHDRValues() throws {
        var recipe = EditRecipe()
        recipe.curves.rgb = points([(0, 0), (0.5, 0.55), (1, 1)])
        let out = try render(recipe, 1.5, 1.5, 1.5)
        #expect(out.x > 1.2)
    }

    @Test func movedWhitePointClipsHighlights() throws {
        var recipe = EditRecipe()
        recipe.curves.rgb = points([(0, 0), (0.8, 1)])
        let out = try render(recipe, 0.7, 0.7, 0.7)  // encoded ≈ 0.85 > 0.8
        #expect(abs(out.x - 1) < 0.01)
    }

    @Test func hueVsSaturationAtZeroMakesGrey() throws {
        var recipe = EditRecipe()
        recipe.curves.hueVsSaturation = points([(0.5, 0)])  // single point: whole curve at 0
        let input = SIMD3<Float>(0.6, 0.2, 0.1)
        let out = try render(recipe, 0.6, 0.2, 0.1)
        #expect(chroma(out) < 0.002)
        #expect(abs(lightness(out) - lightness(input)) < 0.01)
    }

    @Test func luminanceVsSaturationBoostsChroma() throws {
        var recipe = EditRecipe()
        recipe.curves.luminanceVsSaturation = points([(0.5, 0.75)])
        let input = SIMD3<Float>(0.3, 0.25, 0.2)
        let out = try render(recipe, 0.3, 0.25, 0.2)
        #expect(chroma(out) > chroma(input) * 1.3)
        #expect(abs(lightness(out) - lightness(input)) < 0.01)
    }

    @Test func hueCurvesLeaveGreyAlone() throws {
        var recipe = EditRecipe()
        recipe.curves.hueVsHue = points([(0.5, 1)])
        recipe.curves.hueVsLuminance = points([(0.5, 0)])
        let out = try render(recipe, 0.4, 0.4, 0.4)
        #expect(abs(out.x - 0.4) < 1e-3 && abs(out.y - 0.4) < 1e-3 && abs(out.z - 0.4) < 1e-3)
    }

    @Test func hueVsHueRotatesOnlyMatchingHues() throws {
        // Lift the curve only around the hue of a saturated red; blue stays.
        let red = SIMD3<Float>(0.6, 0.05, 0.05)
        let redLab = OKLab.fromLinearSRGB(0.6, 0.05, 0.05)
        var redHue = atan2(redLab.b, redLab.a) / (2 * .pi)
        if redHue < 0 { redHue += 1 }
        var recipe = EditRecipe()
        var pts = try #require(CurveEditing.insert(at: redHue, into: [], channel: .hueVsHue))
        pts.points = CurveEditing.move(pts.index, to: CurvePoint(x: redHue, y: 0.8), in: pts.points, channel: .hueVsHue)
        recipe.curves.hueVsHue = pts.points

        let out = try render(recipe, 0.6, 0.05, 0.05)
        let outLab = OKLab.fromLinearSRGB(Double(out.x), Double(out.y), Double(out.z))
        let shift = atan2(outLab.b, outLab.a) - atan2(redLab.b, redLab.a)
        #expect(shift > 0.2)
        #expect(abs(lightness(out) - lightness(red)) < 0.02)

        let blue = try render(recipe, 0.05, 0.1, 0.6)
        #expect(abs(blue.x - 0.05) < 2e-3 && abs(blue.y - 0.1) < 2e-3 && abs(blue.z - 0.6) < 2e-3)
    }
}

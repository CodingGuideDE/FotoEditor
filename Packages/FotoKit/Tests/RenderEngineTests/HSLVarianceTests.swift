import CoreImage
import EditModel
import Foundation
import Testing
import simd

@testable import RenderEngine

/// HSL variance: colour contrast within one colour, edge-aware.
struct HSLVarianceTests {
    private let space = RenderContext.workingColorSpace
    /// Large enough that the neighbourhood (0.8 % of the long edge ≈ 4 px) spans several stripes.
    private let size = 512

    private func patch(_ r: Double, _ g: Double, _ b: Double, _ rect: CGRect) throws -> CIImage {
        let color = try #require(CIColor(red: r, green: g, blue: b, alpha: 1, colorSpace: space))
        return CIImage(color: color).cropped(to: rect)
    }

    /// Stripes of two slightly different reds (2 px wide), on the left half; blue stripes on the right.
    private func stripes() throws -> CIImage {
        var image = try patch(0, 0, 0, CGRect(x: 0, y: 0, width: size, height: size))
        for x in stride(from: 0, to: size, by: 2) {
            let isLeft = x < size / 2
            let even = (x / 2) % 2 == 0
            let color =
                isLeft
                ? (even ? (0.60, 0.12, 0.10) : (0.50, 0.16, 0.12))
                : (even ? (0.10, 0.15, 0.60) : (0.12, 0.19, 0.50))
            image = try patch(color.0, color.1, color.2, CGRect(x: x, y: 0, width: 2, height: size)).composited(
                over: image)
        }
        return image
    }

    private func pixel(_ image: CIImage, x: Int) -> SIMD3<Float> {
        var values = [Float](repeating: 0, count: 4)
        RenderContext.shared.ciContext.render(
            image, toBitmap: &values, rowBytes: 16, bounds: CGRect(x: x, y: size / 2, width: 1, height: 1),
            format: .RGBAf, colorSpace: space)
        return SIMD3(values[0], values[1], values[2])
    }

    /// Red-channel difference between two neighbouring stripes at `x`, `x + 2`.
    private func contrast(_ image: CIImage, at x: Int) -> Float {
        abs(pixel(image, x: x).x - pixel(image, x: x + 2).x) + abs(pixel(image, x: x).y - pixel(image, x: x + 2).y)
    }

    private func render(redVariance: Double) throws -> CIImage {
        var recipe = EditRecipe()
        recipe[.hslRedVariance] = redVariance
        return RenderPipeline().apply(recipe, to: try stripes())
    }

    @Test func kernelCompiles() {
        #expect(HSLKernel.varianceKernel != nil)
    }

    @Test func positiveVarianceRaisesContrastWithinTheColorOnly() throws {
        let original = try stripes()
        let raised = try render(redVariance: 100)
        #expect(contrast(raised, at: 100) > contrast(original, at: 100) * 1.3)
        // Blue stripes are another band: unchanged.
        let blue = pixel(raised, x: 400) - pixel(original, x: 400)
        #expect(abs(blue.x) < 0.002 && abs(blue.y) < 0.002 && abs(blue.z) < 0.002)
    }

    @Test func negativeVarianceMakesTheColorUniform() throws {
        let original = try stripes()
        let even = try render(redVariance: -100)
        #expect(contrast(even, at: 100) < contrast(original, at: 100) * 0.5)
    }

    @Test func zeroVarianceChangesNothing() throws {
        let original = try stripes()
        let same = try render(redVariance: 0)
        #expect(simd_length(pixel(same, x: 100) - pixel(original, x: 100)) < 1e-4)
    }

    /// At the edge between the red and the blue half nothing bleeds or glows.
    @Test func edgesToOtherColorsStayClean() throws {
        let original = try stripes()
        let raised = try render(redVariance: 100)
        for x in [size / 2 - 2, size / 2 - 1] {
            let change = simd_length(pixel(raised, x: x) - pixel(original, x: x))
            if change >= 0.02 {
                Issue.record(
                    "EDGE x \(x): \(pixel(original, x: x)) → \(pixel(raised, x: x)); far \(contrast(raised, at: 100))")
            }
        }
    }
}

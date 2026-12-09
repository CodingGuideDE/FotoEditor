import CoreImage
import EditModel
import Foundation
import Testing

@testable import RenderEngine

/// Color changes inside masks (schema 13): vibrance and the tint color reach the render stages
/// and stay inside the mask.
struct LocalColorTests {
    private let space = RenderContext.workingColorSpace
    private let pipeline = RenderPipeline()
    private let extent = CGRect(x: 0, y: 0, width: 100, height: 100)

    private func grey(_ value: Double) throws -> CIImage {
        let color = try #require(CIColor(red: value, green: value, blue: value, alpha: 1, colorSpace: space))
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
    private func recipe(_ configure: (inout LocalAdjustments) -> Void) -> EditRecipe {
        var mask = LocalAdjustmentMask(
            name: "M", components: [MaskComponent(kind: .radialGradient(RadialGradientMask(feather: 0)))])
        configure(&mask.adjustments)
        var recipe = EditRecipe()
        recipe.masks = [mask]
        return recipe
    }

    @Test func tintColorColorsOnlyTheMaskedArea() throws {
        // Blue tint (220°) at full strength on mid grey.
        let edited = pipeline.apply(
            recipe {
                $0[.gradingGlobalHue] = 220
                $0[.gradingGlobalSaturation] = 100
            }, to: try grey(0.2))
        let inside = pixel(edited, x: 0.5, y: 0.5)
        let outside = pixel(edited, x: 0.02, y: 0.02)
        #expect(inside.z > inside.x + 0.01)  // bluer than red inside
        #expect(abs(outside.x - outside.z) < 0.001)  // still grey outside
    }

    @Test func tintHueChangesTheColor() throws {
        func tinted(_ hue: Double) throws -> SIMD3<Float> {
            pixel(
                pipeline.apply(
                    recipe {
                        $0[.gradingGlobalHue] = hue
                        $0[.gradingGlobalSaturation] = 100
                    }, to: try grey(0.2)), x: 0.5, y: 0.5)
        }
        let red = try tinted(0)
        let blue = try tinted(220)
        #expect(red.x > red.z)
        #expect(blue.z > blue.x)
    }

    @Test func vibranceReachesTheMask() throws {
        let color = try #require(CIColor(red: 0.3, green: 0.2, blue: 0.18, alpha: 1, colorSpace: space))
        let source = CIImage(color: color).cropped(to: extent)
        let edited = pipeline.apply(recipe { $0[.vibrance] = 100 }, to: source)
        let before = pixel(source, x: 0.5, y: 0.5)
        let after = pixel(edited, x: 0.5, y: 0.5)
        #expect(after.x - after.z > before.x - before.z + 0.005)  // more saturated inside
        let outside = pixel(edited, x: 0.02, y: 0.02)
        #expect(abs(outside.x - before.x) < 0.001)
    }

    @Test func amountWithoutHueIsNeutralUntilMoved() {
        var adjustments = LocalAdjustments()
        adjustments[.gradingGlobalHue] = 220
        #expect(!adjustments.isNeutral)  // the hue alone is a setting, even without visible effect
        #expect(!adjustments.asRecipe.colorGrading.hasVisibleEffect)
        adjustments[.gradingGlobalSaturation] = 40
        #expect(adjustments.asRecipe.colorGrading.hasVisibleEffect)
    }
}

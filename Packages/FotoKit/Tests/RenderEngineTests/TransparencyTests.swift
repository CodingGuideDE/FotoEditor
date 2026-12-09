import CoreImage
import EditModel
import Foundation
import Testing

@testable import RenderEngine

/// Pixels outside the photo (empty corners of a straightened photo, transparent PNG areas)
/// must stay empty under every adjustment, and semi-transparent edge pixels must be edited
/// like the opaque color they cover.
struct TransparencyTests {
    private let space = RenderContext.workingColorSpace
    private let pipeline = RenderPipeline()

    /// Premultiplied RGBA of a 1×1 render of `image` at (x, y) in Core Image coordinates.
    private func rgba(_ image: CIImage, x: CGFloat = 0, y: CGFloat = 0) -> SIMD4<Float> {
        var values = [Float](repeating: 0, count: 4)
        RenderContext.shared.ciContext.render(
            image, toBitmap: &values, rowBytes: 16, bounds: CGRect(x: x, y: y, width: 1, height: 1), format: .RGBAf,
            colorSpace: space)
        return SIMD4(values[0], values[1], values[2], values[3])
    }

    /// A patch of one color (components without alpha applied, as `CIColor` takes them).
    private func patch(_ value: Double, alpha: Double) throws -> CIImage {
        let color = try #require(
            CIColor(red: value, green: value * 0.8, blue: value * 0.6, alpha: alpha, colorSpace: space))
        return CIImage(color: color).cropped(to: CGRect(x: 0, y: 0, width: 4, height: 4))
    }

    /// One recipe per custom kernel, each with a strong setting.
    private static var recipes: [(String, EditRecipe)] {
        func make(_ name: String, _ change: (inout EditRecipe) -> Void) -> (String, EditRecipe) {
            var recipe = EditRecipe()
            change(&recipe)
            return (name, recipe)
        }
        return [
            make("blacks") { $0[.blacks] = 100 },
            make("shadows") { $0[.shadows] = 100 },
            make("contrast") { $0[.contrast] = -100 },
            make("vibrance") { $0[.vibrance] = 100 },
            make("hsl") { $0[.hslOrangeLuminance] = 100 },
            make("grading") {
                $0[.gradingShadowsSaturation] = 100
                $0[.gradingShadowsLuminance] = 100
            },
        ]
    }

    @Test func emptyPixelsStayEmpty() throws {
        let empty = try patch(0, alpha: 0)
        for (name, recipe) in Self.recipes {
            let out = rgba(pipeline.apply(recipe, to: empty))
            #expect(out == SIMD4(0, 0, 0, 0), "\(name): \(out)")
        }
    }

    @Test func emptyCornersOfStraightenedPhotoStayEmpty() throws {
        var recipe = EditRecipe()
        recipe.geometry.straighten = 20
        recipe[.blacks] = 100
        let photo = try patch(0.2, alpha: 1).cropped(to: CGRect(x: 0, y: 0, width: 100, height: 100))
        let whole = pipeline.apply(
            recipe, to: photo.clampedToExtent().cropped(to: CGRect(x: 0, y: 0, width: 100, height: 100)),
            includeCrop: false)
        #expect(rgba(whole, x: 1, y: 1) == SIMD4(0, 0, 0, 0))
    }

    @Test func semiTransparentPixelsAreEditedLikeOpaqueOnes() throws {
        for (name, recipe) in Self.recipes {
            let opaque = rgba(pipeline.apply(recipe, to: try patch(0.2, alpha: 1)))
            let half = rgba(pipeline.apply(recipe, to: try patch(0.2, alpha: 0.5)))
            #expect(abs(half.w - 0.5) < 1e-3, "\(name)")
            for channel in 0..<3 {
                #expect(abs(half[channel] - opaque[channel] * 0.5) < 0.004, "\(name): \(half) vs \(opaque)")
            }
        }
    }
}

import CoreImage
import EditModel
import Foundation
import Testing

@testable import RenderEngine

struct StraightenRenderTests {
    private let space = RenderContext.workingColorSpace
    private let pipeline = RenderPipeline()

    private func grey(_ value: Double, width: CGFloat = 100, height: CGFloat = 100) throws -> CIImage {
        let color = try #require(CIColor(red: value, green: value, blue: value, alpha: 1, colorSpace: space))
        return CIImage(color: color).cropped(to: CGRect(x: 0, y: 0, width: width, height: height))
    }

    /// RGBA at a normalized position (top-left origin) of `image`.
    private func pixel(_ image: CIImage, x: Double, y: Double) -> SIMD4<Float> {
        let extent = image.extent
        var values = [Float](repeating: 0, count: 4)
        RenderContext.shared.ciContext.render(
            image, toBitmap: &values, rowBytes: 16,
            bounds: CGRect(
                x: (extent.minX + x * extent.width).rounded(.down),
                y: min((extent.minY + (1 - y) * extent.height).rounded(.down), extent.maxY - 1), width: 1, height: 1),
            format: .RGBAf, colorSpace: space)
        return SIMD4(values[0], values[1], values[2], values[3])
    }

    @Test func turnsClockwiseOnScreen() {
        var geometry = GeometryAdjustments()
        geometry.straighten = 90  // beyond the UI range, but makes the direction obvious
        geometry.straighten = 30
        let transform = RenderPipeline.straightenTransform(
            for: geometry, in: CGRect(x: 0, y: 0, width: 100, height: 100))
        // A point right of the center moves down on screen = lower y in Core Image.
        let moved = CGPoint(x: 90, y: 50).applying(transform)
        #expect(moved.y < 50 && moved.x < 90)
    }

    @Test func croppedStraightenedResultIsWholePixelsAndOpaque() throws {
        let source = try grey(0.3, width: 120, height: 80)
        var recipe = EditRecipe()
        recipe.geometry.straighten = 12.3
        recipe.geometry.crop = StraightenGeometry.fitted(.full, degrees: 12.3, imageSize: source.extent.size)
        let output = pipeline.apply(recipe, to: source)
        let extent = output.extent
        #expect(extent.origin == .zero)
        #expect(extent.width == extent.width.rounded() && extent.height == extent.height.rounded())
        #expect(extent.width < 120 && extent.height < 80)
        for (x, y) in [(0.0, 0.0), (0.999, 0.0), (0.0, 0.999), (0.999, 0.999)] {
            let value = pixel(output, x: x, y: y)
            #expect(value.w > 0.999, "corner \(x),\(y) is not transparent")
            #expect(abs(value.x - 0.3) < 0.01)
        }
    }

    @Test func cropToolShowsTheWholeTurnedPhoto() throws {
        var recipe = EditRecipe()
        recipe.geometry.straighten = 20
        recipe.geometry.crop = StraightenGeometry.fitted(.full, degrees: 20, imageSize: CGSize(width: 100, height: 100))
        let whole = pipeline.apply(recipe, to: try grey(0.3), includeCrop: false)
        #expect(whole.extent == CGRect(x: 0, y: 0, width: 100, height: 100))
        #expect(pixel(whole, x: 0.01, y: 0.01).w < 0.01, "corner outside the turned photo is empty")
        #expect(pixel(whole, x: 0.5, y: 0.5).w > 0.999)
    }

    @Test func maskTurnsWithThePhoto() throws {
        // Oval of radius 5 px at (85, 50) on the photo, +1 EV inside.
        var mask = LocalAdjustmentMask(
            name: "M",
            components: [
                MaskComponent(
                    kind: .radialGradient(
                        RadialGradientMask(
                            center: NormalizedPoint(x: 0.85, y: 0.5), radiusX: 0.05, radiusY: 0.05, feather: 0)))
            ])
        mask.adjustments[.exposure] = 1
        var recipe = EditRecipe()
        recipe.masks = [mask]
        recipe.geometry.straighten = 10
        let edited = pipeline.apply(recipe, to: try grey(0.2), includeCrop: false)
        // Turned 10° clockwise around the center: 35 px right → (34.5, 6.1) px.
        let radians = 10.0 * .pi / 180
        let turned = (x: 0.5 + 0.35 * cos(radians), y: 0.5 + 0.35 * sin(radians))
        #expect(abs(pixel(edited, x: turned.x, y: turned.y).x - 0.4) < 0.01, "mask follows the photo")
        #expect(abs(pixel(edited, x: 0.85, y: 0.5).x - 0.2) < 0.01, "not at the unturned position")
    }
}

import CoreGraphics
import CoreImage
import EditModel
import Foundation
import Testing

@testable import RenderEngine

/// Turns, flips and perspective: the pipeline moves pixels exactly where `GeometryMapping` says,
/// so masks and canvas clicks land on the same spot as the photo.
struct OrientationRenderTests {
    private let context = RenderContext.shared.ciContext
    private let space = RenderContext.workingColorSpace
    private let size = CGSize(width: 200, height: 100)

    /// Black photo of `size` with a white 4 × 4 dot centered on `dot` (pixels, top-left origin).
    private func photo(dot: CGPoint) -> CIImage {
        let black = CIImage(color: .black).cropped(to: CGRect(origin: .zero, size: size))
        let white = CIImage(color: .white).cropped(
            to: CGRect(x: dot.x - 2, y: size.height - dot.y - 2, width: 4, height: 4))
        return white.composited(over: black)
    }

    /// Center of the bright pixels (top-left origin).
    private func brightCenter(_ image: CIImage) -> CGPoint? {
        let extent = image.extent.integral
        let width = Int(extent.width)
        let height = Int(extent.height)
        var pixels = [Float](repeating: 0, count: width * height * 4)
        context.render(
            image, toBitmap: &pixels, rowBytes: width * 16, bounds: extent, format: .RGBAf, colorSpace: space)
        var sum = CGPoint.zero
        var weight: CGFloat = 0
        for y in 0..<height {
            for x in 0..<width {
                let value = CGFloat(pixels[(y * width + x) * 4])
                guard value > 0.2 else { continue }
                // Row 0 of the bitmap is the top.
                sum.x += (CGFloat(x) + 0.5) * value
                sum.y += (CGFloat(y) + 0.5) * value
                weight += value
            }
        }
        guard weight > 0 else { return nil }
        return CGPoint(x: sum.x / weight, y: sum.y / weight)
    }

    static let cases:
        [(turns: Int, flipH: Bool, flipV: Bool, vertical: Double, horizontal: Double, straighten: Double)] = [
            (1, false, false, 0, 0, 0), (2, false, false, 0, 0, 0), (3, false, false, 0, 0, 0),
            (0, true, false, 0, 0, 0), (0, false, true, 0, 0, 0), (1, true, false, 0, 0, 0),
            (0, false, false, 60, 0, 0), (0, false, false, -40, 30, 0), (1, false, true, 50, -70, 5),
            (3, true, false, 0, 0, -8),
        ]

    @Test(arguments: 0..<cases.count)
    func pixelsLandWhereTheMappingSays(index: Int) throws {
        let c = Self.cases[index]
        var geometry = GeometryAdjustments()
        geometry.quarterTurns = c.turns
        geometry.flipHorizontal = c.flipH
        geometry.flipVertical = c.flipV
        geometry.perspectiveVertical = c.vertical
        geometry.perspectiveHorizontal = c.horizontal
        geometry.straighten = c.straighten
        let mapping = GeometryMapping(geometry: geometry, imageSize: size)
        for dot in [CGPoint(x: 60, y: 30), CGPoint(x: 150, y: 70)] {
            let framed = RenderPipeline.framed(photo(dot: dot), geometry: geometry)
            #expect(framed.extent.size == geometry.frameSize(for: size))
            let found = try #require(brightCenter(framed))
            let expected = mapping.framePixel(fromPhoto: dot)
            #expect(hypot(found.x - expected.x, found.y - expected.y) < 1.5, "\(c) \(dot): \(found) vs \(expected)")
            // And back.
            let back = mapping.photoPixel(fromFrame: expected)
            #expect(hypot(back.x - dot.x, back.y - dot.y) < 1e-6)
        }
    }

    @Test func perspectiveLeavesNoEmptyCorners() throws {
        var geometry = GeometryAdjustments()
        geometry.perspectiveVertical = 100
        geometry.perspectiveHorizontal = -100
        let gray = CIImage(color: CIColor(red: 0.5, green: 0.5, blue: 0.5)).cropped(
            to: CGRect(origin: .zero, size: size))
        let framed = RenderPipeline.framed(gray, geometry: geometry)
        for corner in [CGPoint(x: 0, y: 0), CGPoint(x: 199, y: 0), CGPoint(x: 0, y: 99), CGPoint(x: 199, y: 99)] {
            var pixel = [Float](repeating: 0, count: 4)
            context.render(
                framed, toBitmap: &pixel, rowBytes: 16,
                bounds: CGRect(origin: corner, size: CGSize(width: 1, height: 1)),
                format: .RGBAf, colorSpace: space)
            #expect(pixel[3] > 0.99, "corner \(corner)")
        }
    }

    @Test func croppedRotatedPhotoHasTheFramesAspect() {
        var recipe = EditRecipe()
        recipe.geometry.quarterTurns = 1
        recipe.geometry.crop = NormalizedRect(x: 0, y: 0, width: 1, height: 0.5)
        let image = RenderPipeline().apply(recipe, to: photo(dot: CGPoint(x: 10, y: 10)))
        // Frame 100 × 200, the top half of it.
        #expect(image.extent.size == CGSize(width: 100, height: 100))
    }

    /// A mask stays on the same spot of the photo when it is turned, mirrored and corrected.
    @Test(arguments: [0, 1, 2]) func masksFollowTheTurnedPhoto(variant: Int) throws {
        var recipe = EditRecipe()
        if variant >= 1 { recipe.geometry.quarterTurns = 1 }
        if variant >= 2 {
            recipe.geometry.flipVertical = true
            recipe.geometry.perspectiveVertical = 40
        }
        let spot = NormalizedPoint(x: 0.25, y: 0.3)
        var adjustments = LocalAdjustments()
        adjustments.light.exposure = 3
        recipe.masks = [
            LocalAdjustmentMask(
                name: "Spot",
                components: [
                    MaskComponent(
                        kind: .radialGradient(
                            RadialGradientMask(center: spot, radiusX: 0.04, radiusY: 0.06, feather: 0)))
                ],
                adjustments: adjustments)
        ]
        // Linear 0.1: +3 EV makes 0.8 inside the mask, well above `brightCenter`'s threshold.
        let color = try #require(CIColor(red: 0.1, green: 0.1, blue: 0.1, alpha: 1, colorSpace: space))
        let gray = CIImage(color: color).cropped(to: CGRect(origin: .zero, size: size))
        let rendered = RenderPipeline().apply(recipe, to: gray)
        let found = try #require(brightCenter(rendered), "variant \(variant) extent \(rendered.extent)")
        let expected = GeometryMapping(geometry: recipe.geometry, imageSize: size)
            .framePixel(fromPhoto: CGPoint(x: spot.x * size.width, y: spot.y * size.height))
        #expect(hypot(found.x - expected.x, found.y - expected.y) < 2, "\(found) vs \(expected)")
    }
}

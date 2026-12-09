import CoreImage
import EditModel
import Foundation
import Testing

@testable import Masking

struct LassoMaskTests {
    private let renderer = MaskRenderer()
    private let extent = CGRect(x: 0, y: 0, width: 200, height: 100)
    private let space = CGColorSpace(name: CGColorSpace.extendedLinearSRGB) ?? CGColorSpaceCreateDeviceRGB()
    private var context: CIContext {
        CIContext(options: [.workingColorSpace: space, .workingFormat: CIFormat.RGBAh])
    }

    /// Mask value at a normalized position (top-left origin), read from the red channel.
    private func value(_ image: CIImage, x: Double, y: Double) -> Float {
        let px = (extent.minX + x * extent.width).rounded(.down)
        let py = (extent.maxY - y * extent.height).rounded(.down)
        var pixel = [Float](repeating: 0, count: 4)
        context.render(
            image, toBitmap: &pixel, rowBytes: 16,
            bounds: CGRect(x: px, y: min(py, extent.maxY - 1), width: 1, height: 1),
            format: .RGBAf, colorSpace: space)
        return pixel[0]
    }

    private func mask(_ lasso: LassoMask) -> CIImage {
        renderer.mask(
            for: LocalAdjustmentMask(name: "Test", components: [MaskComponent(kind: .lasso(lasso))]), in: extent)
    }

    /// A square outline in normalized coordinates.
    private func square(_ x0: Double, _ y0: Double, _ x1: Double, _ y1: Double, subtract: Bool = false)
        -> LassoMask.Region
    {
        LassoMask.Region(
            points: [
                NormalizedPoint(x: x0, y: y0), NormalizedPoint(x: x1, y: y0), NormalizedPoint(x: x1, y: y1),
                NormalizedPoint(x: x0, y: y1),
            ], isSubtracting: subtract)
    }

    @Test func encircledAreaIsSelected() {
        let image = mask(LassoMask(regions: [square(0.2, 0.2, 0.6, 0.8)], feather: 0))
        #expect(value(image, x: 0.4, y: 0.5) > 0.99)
        #expect(value(image, x: 0.8, y: 0.5) < 0.01)
        #expect(value(image, x: 0.4, y: 0.1) < 0.01, "top-left origin: above the outline")
    }

    @Test func subtractedRegionCutsAHole() {
        let image = mask(
            LassoMask(regions: [square(0.1, 0.1, 0.9, 0.9), square(0.4, 0.4, 0.6, 0.6, subtract: true)], feather: 0))
        #expect(value(image, x: 0.2, y: 0.5) > 0.99)
        #expect(value(image, x: 0.5, y: 0.5) < 0.01)
    }

    @Test func featherSoftensTheEdge() {
        let hard = mask(LassoMask(regions: [square(0.2, 0.2, 0.6, 0.8)], feather: 0))
        let soft = mask(LassoMask(regions: [square(0.2, 0.2, 0.6, 0.8)], feather: 100))
        // Just outside the edge: nothing when hard, partly selected when soft.
        #expect(value(hard, x: 0.62, y: 0.5) < 0.01)
        #expect(value(soft, x: 0.62, y: 0.5) > 0.1)
        // Deep inside stays fully selected.
        #expect(value(soft, x: 0.4, y: 0.5) > 0.95)
    }

    @Test func fewerThanThreePointsIsEmpty() {
        let line = LassoMask.Region(points: [NormalizedPoint(x: 0.1, y: 0.1), NormalizedPoint(x: 0.9, y: 0.9)])
        let image = mask(LassoMask(regions: [line], feather: 0))
        #expect(value(image, x: 0.5, y: 0.5) < 0.01)
        #expect(value(mask(LassoMask()), x: 0.5, y: 0.5) < 0.01)
    }

    @Test func outlinePastTheBorderSelectsUpToTheBorder() {
        let image = mask(LassoMask(regions: [square(-0.2, -0.2, 0.5, 1.2)], feather: 50))
        #expect(value(image, x: 0.01, y: 0.5) > 0.95)
    }

    @Test func roundTripsThroughJSON() throws {
        let component = MaskComponent(
            operation: .add, kind: .lasso(LassoMask(regions: [square(0.1, 0.1, 0.3, 0.3, subtract: true)], feather: 35))
        )
        let data = try JSONEncoder().encode(component)
        #expect(try JSONDecoder().decode(MaskComponent.self, from: data) == component)
        #expect(try #require(String(data: data, encoding: .utf8)).contains(#""type":"lasso""#))
    }
}

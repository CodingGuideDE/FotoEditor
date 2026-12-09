import CoreGraphics
import CoreImage
import EditModel
import Foundation
import Testing
import Vision

@testable import Masking

struct ObjectMaskTests {
    private let extent = CGRect(x: 0, y: 0, width: 200, height: 100)
    private let space = CGColorSpace(name: CGColorSpace.extendedLinearSRGB)!
    private let context = CIContext(options: [
        .workingColorSpace: CGColorSpace(name: CGColorSpace.extendedLinearSRGB)!, .workingFormat: CIFormat.RGBAh,
    ])

    private func value(_ image: CIImage, x: Double, y: Double) -> Float {
        let px = (extent.minX + x * extent.width).rounded(.down)
        let py = (extent.maxY - y * extent.height).rounded(.down)
        var pixel = [Float](repeating: 0, count: 4)
        context.render(
            image, toBitmap: &pixel, rowBytes: 16,
            bounds: CGRect(x: px, y: min(py, extent.maxY - 1), width: 1, height: 1), format: .RGBAf, colorSpace: space)
        return pixel[0]
    }

    /// 20 × 10 plane, filled where `isInside(x, y)` (rows top to bottom).
    private static func plane(_ isInside: (Int, Int) -> Bool) -> SubjectSegmentation.Objects {
        var data = Data(count: 200)
        for y in 0..<10 {
            for x in 0..<20 where isInside(x, y) { data[y * 20 + x] = 255 }
        }
        return SubjectSegmentation.Objects(width: 20, height: 10, planes: [data])
    }

    private func render(_ object: ObjectMask, _ renderer: MaskRenderer) -> CIImage {
        renderer.mask(
            for: LocalAdjustmentMask(name: "Test", components: [MaskComponent(kind: .object(object))]), in: extent)
    }

    private static let seed = ObjectMask.Prompt(point: NormalizedPoint(x: 0.25, y: 0.25))

    @Test func computedObjectMaskIsDrawnInPlace() {
        let renderer = MaskRenderer()
        let object = ObjectMask(prompts: [Self.seed])
        #expect(renderer.missingObjectMasks(for: recipe(with: object)) == [object])
        renderer.setObjectMask(Self.plane { x, y in x < 10 && y < 5 }, for: object)  // top-left quarter
        #expect(renderer.missingObjectMasks(for: recipe(with: object)).isEmpty)
        let image = render(object, renderer)
        #expect(value(image, x: 0.25, y: 0.25) > 0.99)
        #expect(value(image, x: 0.25, y: 0.75) < 0.01)
        #expect(value(image, x: 0.75, y: 0.25) < 0.01)
    }

    @Test func withoutClicksOrResultNothingIsSelected() {
        let renderer = MaskRenderer()
        #expect(value(render(ObjectMask(), renderer), x: 0.5, y: 0.5) < 0.01)
        #expect(value(render(ObjectMask(prompts: [Self.seed]), renderer), x: 0.25, y: 0.25) < 0.01)
    }

    /// While a refinement is computed, the previous result of the same object stays visible.
    @Test func refinementShowsPreviousResultUntilItsOwnIsReady() {
        let renderer = MaskRenderer()
        let first = ObjectMask(prompts: [Self.seed])
        renderer.setObjectMask(Self.plane { x, _ in x < 10 }, for: first)  // left half
        var refined = first
        refined.prompts.append(.init(point: NormalizedPoint(x: 0.75, y: 0.5)))
        #expect(renderer.missingObjectMasks(for: recipe(with: refined)) == [refined])
        #expect(value(render(refined, renderer), x: 0.25, y: 0.5) > 0.99)  // previous result
        renderer.setObjectMask(Self.plane { _, _ in true }, for: refined)
        #expect(value(render(refined, renderer), x: 0.75, y: 0.5) > 0.99)
    }

    @Test func differentSeedDoesNotReuseAnotherObject() {
        let renderer = MaskRenderer()
        renderer.setObjectMask(Self.plane { _, _ in true }, for: ObjectMask(prompts: [Self.seed]))
        let other = ObjectMask(prompts: [.init(point: NormalizedPoint(x: 0.8, y: 0.8))])
        #expect(value(render(other, renderer), x: 0.5, y: 0.5) < 0.01)
    }

    /// Changing the feather reuses the computed mask (Vision does not run again) and only softens
    /// the edge: the inside stays selected, the outside far from the edge stays unselected.
    @Test func featherSoftensTheEdgeWithoutRecomputing() {
        let renderer = MaskRenderer()
        let hard = ObjectMask(prompts: [Self.seed])
        renderer.setObjectMask(Self.plane { x, _ in x < 10 }, for: hard)  // left half
        var soft = hard
        soft.feather = 100
        #expect(renderer.missingObjectMasks(for: recipe(with: soft)).isEmpty)
        #expect(renderer.objectMaskResult(for: soft) != nil)

        let hardImage = render(hard, renderer)
        let softImage = render(soft, renderer)
        // Just inside and outside the edge at x = 0.5 (outside the few pixels where scaling the
        // 20-pixel plane up interpolates): hard is 1 / 0, soft is in between.
        #expect(value(hardImage, x: 0.47, y: 0.5) > 0.99)
        #expect(value(hardImage, x: 0.53, y: 0.5) < 0.01)
        let inside = value(softImage, x: 0.47, y: 0.5)
        let outside = value(softImage, x: 0.53, y: 0.5)
        #expect(inside < 0.97 && inside > 0.5, "inside \(inside)")
        #expect(outside > 0.03 && outside < 0.5, "outside \(outside)")
        // Far from the edge nothing changes; at the photo's border the object stays selected.
        #expect(value(softImage, x: 0.01, y: 0.5) > 0.99)
        #expect(value(softImage, x: 0.95, y: 0.5) < 0.01)
    }

    @Test func featherIsResolutionIndependent() {
        let preview = MaskRenderer.objectFeatherSigma(feather: 50, longEdge: 1000)
        let export = MaskRenderer.objectFeatherSigma(feather: 50, longEdge: 4000)
        #expect(abs(export - 4 * preview) < 1e-9)
        #expect(MaskRenderer.objectFeatherSigma(feather: 0, longEdge: 4000) == 0)
        #expect(
            MaskRenderer.objectFeatherSigma(feather: 500, longEdge: 1000)
                == MaskRenderer.objectFeatherSigma(feather: 100, longEdge: 1000))
    }

    private func recipe(with object: ObjectMask) -> EditRecipe {
        var recipe = EditRecipe()
        recipe.masks = [LocalAdjustmentMask(name: "Test", components: [MaskComponent(kind: .object(object))])]
        return recipe
    }

    // MARK: Vision helpers

    @available(macOS 27.0, *)
    @Test func visionPointsHaveABottomLeftOrigin() {
        let point = ObjectSegmenter.visionPoint(NormalizedPoint(x: 0.2, y: 0.1))
        #expect(abs(point.x - 0.2) < 1e-9 && abs(point.y - 0.9) < 1e-9)
    }

    @available(macOS 27.0, *)
    @Test func maskImageBecomesAPlaneWithRowsTopToBottom() throws {
        // 4 × 2 grey mask: top row white, bottom row black; drawn into an 8 × 4 plane.
        let space = try #require(CGColorSpace(name: CGColorSpace.linearGray))
        let bitmap = try #require(
            CGContext(
                data: nil, width: 4, height: 2, bitsPerComponent: 8, bytesPerRow: 4, space: space,
                bitmapInfo: CGImageAlphaInfo.none.rawValue))
        bitmap.setFillColor(gray: 1, alpha: 1)
        bitmap.fill(CGRect(x: 0, y: 1, width: 4, height: 1))  // CoreGraphics y up: row 1 is the top
        let mask = try #require(bitmap.makeImage())
        let plane = try #require(ObjectSegmenter.plane(from: mask, width: 8, height: 4))
        #expect(plane.count == 32)
        #expect(plane[0] > 200)  // top-left
        #expect(plane[31] < 50)  // bottom-right
    }

    /// Runs the real request. The first run on a Mac downloads the system model (about 20 s);
    /// afterwards it is local. Checks only the shape of the result: whether Vision finds an
    /// object in a drawing is up to the model.
    @available(macOS 27.0, *)
    @Test(.timeLimit(.minutes(2))) func visionComputesAnObjectMask() async throws {
        try await ObjectSegmenter.ensureModel()
        #expect(ObjectSegmenter.isModelEnsured)
        let photo = CIImage(color: CIColor(red: 0.2, green: 0.5, blue: 0.9))
            .cropped(to: CGRect(x: 0, y: 0, width: 600, height: 400))
        let disc = CIImage(color: CIColor(red: 0.9, green: 0.3, blue: 0.1))
            .cropped(to: CGRect(x: 200, y: 100, width: 200, height: 200))
        let segmenter = ObjectSegmenter(image: disc.composited(over: photo), context: context)
        let object = ObjectMask(prompts: [.init(point: NormalizedPoint(x: 0.5, y: 0.5))])
        let result = try await segmenter.mask(for: object)
        #expect(result.width == 600 && result.height == 400 && result.count == 1)
    }
}

import CoreImage
import EditModel
import Foundation
import Testing

@testable import Masking

struct MaskRendererTests {
    private let renderer = MaskRenderer()
    private let extent = CGRect(x: 0, y: 0, width: 200, height: 100)
    private let space = CGColorSpace(name: CGColorSpace.extendedLinearSRGB)!
    private let context = CIContext(options: [
        .workingColorSpace: CGColorSpace(name: CGColorSpace.extendedLinearSRGB)!, .workingFormat: CIFormat.RGBAh,
    ])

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

    private func mask(_ kind: MaskComponent.Kind, inverted: Bool = false, opacity: Double = 100) -> CIImage {
        renderer.mask(
            for: LocalAdjustmentMask(
                name: "Test", isInverted: inverted, opacity: opacity, components: [MaskComponent(kind: kind)]),
            in: extent)
    }

    // MARK: Linear

    @Test func linearGradientIsFullAtStartAndZeroAtEnd() {
        let image = mask(.linearGradient(LinearGradientMask()))  // top (y 0.1) → middle (y 0.5)
        #expect(value(image, x: 0.5, y: 0.02) > 0.99)
        #expect(value(image, x: 0.5, y: 0.8) < 0.01)
        let middle = value(image, x: 0.5, y: 0.3)
        #expect(middle > 0.3 && middle < 0.7)
    }

    @Test func linearGradientIsConstantAlongItsLines() {
        let image = mask(.linearGradient(LinearGradientMask()))
        #expect(abs(value(image, x: 0.1, y: 0.3) - value(image, x: 0.9, y: 0.3)) < 0.01)
    }

    @Test func linearGradientFollowsRotation() {
        // Left → right instead of top → bottom.
        let gradient = LinearGradientMask(start: NormalizedPoint(x: 0.1, y: 0.5), end: NormalizedPoint(x: 0.4, y: 0.5))
        let image = mask(.linearGradient(gradient))
        #expect(value(image, x: 0.02, y: 0.5) > 0.99)
        #expect(value(image, x: 0.8, y: 0.5) < 0.01)
    }

    // MARK: Radial

    @Test func radialGradientIsFullInsideAndZeroOutside() {
        let image = mask(.radialGradient(RadialGradientMask(radiusX: 0.3, radiusY: 0.3, feather: 50)))
        #expect(value(image, x: 0.5, y: 0.5) > 0.99)
        #expect(value(image, x: 0.95, y: 0.5) < 0.01)
        #expect(value(image, x: 0.5, y: 0.02) < 0.99)
    }

    @Test func radialFeatherZeroIsHardEdge() {
        let image = mask(.radialGradient(RadialGradientMask(radiusX: 0.3, radiusY: 0.3, feather: 0)))
        #expect(value(image, x: 0.5 + 0.28, y: 0.5) > 0.99)  // just inside (60 px of 60)
        #expect(value(image, x: 0.5 + 0.32, y: 0.5) < 0.01)  // just outside
    }

    @Test func radialRotationTurnsEllipse() {
        // Wide, flat ellipse: 0.4 × width horizontally, 0.1 × height vertically.
        let flat = RadialGradientMask(radiusX: 0.4, radiusY: 0.1, feather: 0)
        let image = mask(.radialGradient(flat))
        #expect(value(image, x: 0.8, y: 0.5) > 0.99)
        // Turned by 90°: the long axis (80 px) now runs vertically and reaches the top edge.
        var turned = flat
        turned.rotationDegrees = 90
        let rotated = mask(.radialGradient(turned))
        #expect(value(rotated, x: 0.8, y: 0.5) < 0.01)
        #expect(value(rotated, x: 0.5, y: 0.1) > 0.99)
    }

    // MARK: Brush

    private func stroke(_ points: [NormalizedPoint], eraser: Bool = false, flow: Double = 100) -> BrushMask.Stroke {
        BrushMask.Stroke(points: points, radius: 5, feather: 0, flow: flow, isEraser: eraser)
    }

    @Test func brushStrokeCoversItsPath() {
        let line = stroke([NormalizedPoint(x: 0.2, y: 0.5), NormalizedPoint(x: 0.8, y: 0.5)])
        let image = mask(.brush(BrushMask(strokes: [line])))
        #expect(value(image, x: 0.5, y: 0.5) > 0.99)
        #expect(value(image, x: 0.5, y: 0.1) < 0.01)
        #expect(value(image, x: 0.95, y: 0.5) < 0.01)
    }

    @Test func singleClickPaintsADot() {
        let image = mask(.brush(BrushMask(strokes: [stroke([NormalizedPoint(x: 0.5, y: 0.5)])])))
        #expect(value(image, x: 0.5, y: 0.5) > 0.99)
        #expect(value(image, x: 0.7, y: 0.5) < 0.01)
    }

    @Test func eraserRemovesPaint() {
        let paint = stroke([NormalizedPoint(x: 0.2, y: 0.5), NormalizedPoint(x: 0.8, y: 0.5)])
        let erase = stroke([NormalizedPoint(x: 0.5, y: 0.2), NormalizedPoint(x: 0.5, y: 0.8)], eraser: true)
        let image = mask(.brush(BrushMask(strokes: [paint, erase])))
        #expect(value(image, x: 0.5, y: 0.5) < 0.01)
        #expect(value(image, x: 0.3, y: 0.5) > 0.99)
    }

    @Test func flowLimitsOpacityAndBuildsUp() {
        let dot = stroke([NormalizedPoint(x: 0.5, y: 0.5)], flow: 50)
        let once = value(mask(.brush(BrushMask(strokes: [dot]))), x: 0.5, y: 0.5)
        let twice = value(mask(.brush(BrushMask(strokes: [dot, dot]))), x: 0.5, y: 0.5)
        #expect(abs(once - 0.5) < 0.02)
        #expect(abs(twice - 0.75) < 0.02)
    }

    @Test func emptyBrushIsEmpty() {
        #expect(value(mask(.brush(BrushMask())), x: 0.5, y: 0.5) < 0.001)
    }

    // MARK: Mask options

    @Test func invertAndOpacity() {
        let kind = MaskComponent.Kind.radialGradient(RadialGradientMask(feather: 0))
        #expect(value(mask(kind, inverted: true), x: 0.5, y: 0.5) < 0.01)
        #expect(value(mask(kind, inverted: true), x: 0.98, y: 0.5) > 0.99)
        #expect(abs(value(mask(kind, opacity: 40), x: 0.5, y: 0.5) - 0.4) < 0.02)
    }

    @Test func componentsCombine() {
        let left = MaskComponent(
            kind: .linearGradient(
                LinearGradientMask(start: NormalizedPoint(x: 0.4, y: 0.5), end: NormalizedPoint(x: 0.41, y: 0.5))))
        let dot = MaskComponent.Kind.brush(BrushMask(strokes: [stroke([NormalizedPoint(x: 0.2, y: 0.5)])]))
        func combined(_ operation: MaskComponent.Operation) -> CIImage {
            renderer.mask(
                for: LocalAdjustmentMask(
                    name: "T", components: [left, MaskComponent(operation: operation, kind: dot)]),
                in: extent)
        }
        // left half ∪ dot / left half − dot / left half ∩ dot
        #expect(value(combined(.add), x: 0.3, y: 0.5) > 0.99)
        #expect(value(combined(.subtract), x: 0.2, y: 0.5) < 0.01)
        #expect(value(combined(.subtract), x: 0.3, y: 0.2) > 0.99)
        #expect(value(combined(.intersect), x: 0.3, y: 0.2) < 0.01)
        #expect(value(combined(.intersect), x: 0.2, y: 0.5) > 0.99)
    }

    @Test func worksWithOffsetExtent() {
        let offset = CGRect(x: 50, y: 30, width: 200, height: 100)
        let image = renderer.mask(
            for: LocalAdjustmentMask(
                name: "T", components: [MaskComponent(kind: .radialGradient(RadialGradientMask()))]),
            in: offset)
        #expect(image.extent == offset)
    }
}

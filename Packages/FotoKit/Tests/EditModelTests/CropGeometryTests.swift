import Foundation
import Testing

@testable import EditModel

struct CropGeometryTests {
    /// 3:2 landscape image, like most camera RAWs.
    private let image = CGSize(width: 6000, height: 4000)

    private func pixelAspect(_ rect: NormalizedRect, _ size: CGSize? = nil) -> Double {
        let size = size ?? image
        return (rect.width * size.width) / (rect.height * size.height)
    }

    private func isInsideImage(_ rect: NormalizedRect) -> Bool {
        rect.x >= 0 && rect.y >= 0 && rect.maxX <= 1 + 1e-12 && rect.maxY <= 1 + 1e-12
    }

    // MARK: Aspect ratios

    @Test func aspectRatios() {
        #expect(CropAspect(preset: .free).pixelAspectRatio(imageSize: image) == nil)
        #expect(CropAspect(preset: .square).pixelAspectRatio(imageSize: image) == 1)
        #expect(CropAspect(preset: .ratio16x9).pixelAspectRatio(imageSize: image) == 16.0 / 9)
        #expect(CropAspect(preset: .ratio5x4, orientation: .portrait).pixelAspectRatio(imageSize: image) == 4.0 / 5)
        #expect(CropAspect(preset: .original).pixelAspectRatio(imageSize: image) == 1.5)
        #expect(CropAspect(preset: .original, orientation: .portrait).pixelAspectRatio(imageSize: image) == 2.0 / 3)
        #expect(CropAspect(preset: .original).pixelAspectRatio(imageSize: CGSize(width: 0, height: 0)) == nil)
    }

    @Test func presetRawValuesAreStable() {
        // Persisted in recipes – changing them breaks old edits.
        #expect(
            CropAspect.Preset.allCases.map(\.rawValue) == [
                "free", "original", "square", "ratio5x4", "ratio4x3", "ratio3x2", "ratio16x9",
            ])
    }

    // MARK: Fitting

    @Test func fittingSquareOnLandscapeUsesFullHeightCentered() {
        let fitted = CropGeometry.fitted(.full, aspect: 1, imageSize: image)
        #expect(fitted.height == 1)
        #expect(abs(pixelAspect(fitted) - 1) < 1e-9)
        #expect(abs(fitted.midX - 0.5) < 1e-9)
    }

    @Test func fittingOriginalOnFullImageStaysNeutral() {
        let fitted = CropGeometry.fitted(.full, aspect: 1.5, imageSize: image)
        #expect(fitted == .full)
    }

    @Test func fittingKeepsBoxCenterWhenPossible() {
        let crop = NormalizedRect(x: 0.6, y: 0.1, width: 0.2, height: 0.2)
        let fitted = CropGeometry.fitted(crop, aspect: 1, imageSize: image)
        // Square of full height can't be centered at x = 0.7 → pushed against the right edge.
        #expect(abs(fitted.maxX - 1) < 1e-9)
        #expect(isInsideImage(fitted))
    }

    @Test func fittingWithoutAspectKeepsCrop() {
        let crop = NormalizedRect(x: 0.1, y: 0.2, width: 0.3, height: 0.4)
        #expect(CropGeometry.fitted(crop, aspect: nil, imageSize: image) == crop)
    }

    // MARK: Moving

    @Test func movingStopsAtImageEdges() {
        let crop = NormalizedRect(x: 0.2, y: 0.2, width: 0.5, height: 0.5)
        let moved = CropGeometry.moved(crop, dx: 0.9, dy: -0.9)
        #expect(moved == NormalizedRect(x: 0.5, y: 0, width: 0.5, height: 0.5))
    }

    // MARK: Free resize

    @Test func freeCornerFollowsPointer() {
        let resized = CropGeometry.resized(
            .full, handle: .topLeft, to: (0.2, 0.3), aspect: nil, imageSize: image)
        #expect(resized == NormalizedRect(x: 0.2, y: 0.3, width: 0.8, height: 0.7))
    }

    @Test func freeEdgeMovesOnlyThatEdge() {
        let resized = CropGeometry.resized(.full, handle: .right, to: (0.6, 0.1), aspect: nil, imageSize: image)
        #expect(resized == NormalizedRect(x: 0, y: 0, width: 0.6, height: 1))
    }

    @Test func freeResizeIsClampedToImageAndMinimumSize() {
        let outside = CropGeometry.resized(.full, handle: .bottomRight, to: (1.5, 2), aspect: nil, imageSize: image)
        #expect(outside == .full)

        // Dragging the left edge past the right edge stops at the minimum size.
        let collapsed = CropGeometry.resized(.full, handle: .left, to: (1.2, 0.5), aspect: nil, imageSize: image)
        let minimum = CropGeometry.minimumSide(for: image)
        #expect(abs(collapsed.width * image.width - minimum) < 1e-6)
        #expect(abs(collapsed.maxX - 1) < 1e-12)
    }

    // MARK: Fixed-aspect resize

    @Test(arguments: CropHandle.allCases)
    func fixedAspectIsKeptForEveryHandle(handle: CropHandle) {
        let start = CropGeometry.fitted(.full, aspect: 1, imageSize: image)
        let anchor = handle.position(on: start)
        for (dx, dy) in [(-0.3, -0.2), (0.15, 0.1), (0.4, -0.05), (-2, 2)] {
            let resized = CropGeometry.resized(
                start, handle: handle, to: (anchor.x + dx, anchor.y + dy), aspect: 1, imageSize: image)
            #expect(abs(pixelAspect(resized) - 1) < 1e-6, "\(handle) \(dx),\(dy)")
            #expect(isInsideImage(resized), "\(handle) \(dx),\(dy)")
            #expect(
                min(resized.width * image.width, resized.height * image.height) >= CropGeometry.minimumSide(for: image)
                    - 1e-6)
        }
    }

    @Test func fixedCornerKeepsOppositeCorner() {
        let start = NormalizedRect(x: 0.2, y: 0.2, width: 0.4, height: 0.6)  // 2400×2400 px = 1:1
        let resized = CropGeometry.resized(start, handle: .bottomRight, to: (0.5, 0.5), aspect: 1, imageSize: image)
        #expect(resized.x == 0.2 && resized.y == 0.2)
        // Pointer at 1800×1200 px from the anchor → grows to cover it: 1800×1800.
        #expect(abs(resized.width * image.width - 1800) < 1e-6)
        #expect(abs(resized.height * image.height - 1800) < 1e-6)
    }

    @Test func fixedEdgeResizesSymmetricallyAroundCenterLine() {
        let start = NormalizedRect(x: 0.2, y: 0.2, width: 0.4, height: 0.6)  // 1:1, center y = 0.5
        let resized = CropGeometry.resized(start, handle: .right, to: (0.5, 0.5), aspect: 1, imageSize: image)
        #expect(resized.x == 0.2)
        #expect(abs(resized.midY - 0.5) < 1e-9)
        #expect(abs(pixelAspect(resized) - 1) < 1e-6)
    }

    @Test func fixedCornerCannotGrowBeyondImage() {
        let start = CropGeometry.fitted(.full, aspect: 16.0 / 9, imageSize: image)
        let resized = CropGeometry.resized(start, handle: .bottomRight, to: (3, 3), aspect: 16.0 / 9, imageSize: image)
        #expect(isInsideImage(resized))
        #expect(abs(pixelAspect(resized) - 16.0 / 9) < 1e-6)
    }

    @Test func handlePositions() {
        let rect = NormalizedRect(x: 0.1, y: 0.2, width: 0.4, height: 0.6)
        #expect(CropHandle.topLeft.position(on: rect) == (0.1, 0.2))
        #expect(CropHandle.bottom.position(on: rect) == (rect.midX, rect.maxY))
        #expect(CropHandle.allCases.filter(\.isCorner).count == 4)
    }
}

import CoreImage
import Foundation
import RenderEngine
import Testing

@testable import EditorUI

struct CanvasSnapshotTests {
    private let context = RenderContext.shared

    private func pixel(_ image: CIImage, at point: CGPoint) -> [Float] {
        var pixel = [Float](repeating: 0, count: 4)
        context.ciContext.render(
            image, toBitmap: &pixel, rowBytes: 16, bounds: CGRect(origin: point, size: CGSize(width: 1, height: 1)),
            format: .RGBAf, colorSpace: RenderContext.workingColorSpace)
        return pixel
    }

    /// Bottom half red, top half blue, at an offset origin like a cropped photo.
    private func photo() -> CIImage {
        let extent = CGRect(x: 40, y: 20, width: 120, height: 80)
        let red = CIImage(color: CIColor(red: 0.8, green: 0.1, blue: 0.1)).cropped(
            to: CGRect(x: 40, y: 20, width: 120, height: 40))
        let blue = CIImage(color: CIColor(red: 0.1, green: 0.2, blue: 0.9)).cropped(to: extent)
        return red.composited(over: blue)
    }

    @Test func snapshotKeepsExtentOrientationAndColors() throws {
        let image = photo()
        let commandBuffer = try #require(context.commandQueue.makeCommandBuffer())
        let snapshot = try #require(CanvasSnapshot.render(image, context: context, commandBuffer: commandBuffer))
        commandBuffer.commit()
        commandBuffer.waitUntilCompleted()

        #expect(snapshot.extent == image.extent)
        for point in [CGPoint(x: 50, y: 25), CGPoint(x: 150, y: 95)] {
            let expected = pixel(image, at: point)
            let actual = pixel(snapshot, at: point)
            let matches = zip(expected, actual).allSatisfy { abs($0 - $1) < 0.002 }
            #expect(matches, "\(point): \(expected) vs \(actual)")
        }
    }

    @Test func infiniteImagesAreNotSnapshot() throws {
        let commandBuffer = try #require(context.commandQueue.makeCommandBuffer())
        #expect(CanvasSnapshot.render(CIImage(color: .red), context: context, commandBuffer: commandBuffer) == nil)
    }
}

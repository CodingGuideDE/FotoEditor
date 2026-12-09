import CoreImage
import EditModel
import Foundation
import MediaIO

/// Reads colors from the photo for pipettes. Runs off the main actor.
public enum ColorSampler {
    /// Edge length (preview pixels) of the square that is averaged, so a pick is not thrown
    /// off by noise or a single odd pixel.
    static let sampleSize: CGFloat = 5

    /// The OKLab color entering the HSL stage at `point` (Core Image coordinates of the
    /// preview source), averaged over a small square. `nil` if the point is outside the image.
    @concurrent
    public static func hslInputColor(
        recipe: EditRecipe, source: DecodedImage, at point: CGPoint
    ) async -> (lightness: Double, a: Double, b: Double)? {
        averageColor(of: RenderPipeline().hslInput(recipe, to: source.image), at: point)
    }

    /// Like `hslInputColor(recipe:source:at:)`, for the HSL adjustments of mask `id`: the color
    /// entering them (`RenderPipeline.localHSLInput`). `nil` if there is no such mask.
    /// `pipeline` must be the one that renders the photo, so the mask has its Vision results.
    @concurrent
    public static func hslInputColor(
        mask id: UUID, recipe: EditRecipe, source: DecodedImage, pipeline: RenderPipeline, at point: CGPoint
    ) async -> (lightness: Double, a: Double, b: Double)? {
        guard let image = pipeline.localHSLInput(recipe, mask: id, to: source.image) else { return nil }
        return averageColor(of: image, at: point)
    }

    private static func averageColor(
        of image: CIImage, at point: CGPoint
    ) -> (lightness: Double, a: Double, b: Double)? {
        let extent = image.extent
        guard extent.contains(point) else { return nil }
        let half = sampleSize / 2
        let area = CGRect(x: point.x - half, y: point.y - half, width: sampleSize, height: sampleSize)
            .intersection(extent)
        guard !area.isNull, !area.isEmpty else { return nil }

        let average = CIFilter(
            name: "CIAreaAverage",
            parameters: [
                kCIInputImageKey: image, kCIInputExtentKey: CIVector(cgRect: area),
            ])
        guard let output = average?.outputImage else { return nil }
        var pixel = [Float](repeating: 0, count: 4)
        let space = RenderContext.workingColorSpace
        RenderContext.shared.ciContext.render(
            output, toBitmap: &pixel, rowBytes: 4 * MemoryLayout<Float>.size,
            bounds: CGRect(x: output.extent.minX, y: output.extent.minY, width: 1, height: 1),
            format: .RGBAf, colorSpace: space)
        let lab = OKLab.fromLinearSRGB(Double(pixel[0]), Double(pixel[1]), Double(pixel[2]))
        return (lab.l, lab.a, lab.b)
    }
}

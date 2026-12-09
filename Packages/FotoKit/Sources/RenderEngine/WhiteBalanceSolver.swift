import CoreImage
import EditModel
import Foundation
import MediaIO

/// Finds temperature and tint for the white balance pipette and auto white balance.
/// Runs off the main actor.
///
/// The solver renders sample colours through the real `WhiteBalanceStage`, so the values it
/// finds make the colour neutral exactly as the canvas and the export show it, whatever the
/// stage does internally.
public enum WhiteBalanceSolver {
    /// Temperature and tint (UI values) of the recipe.
    public struct Result: Sendable, Hashable {
        public var temperature: Double
        public var tint: Double

        public init(temperature: Double, tint: Double) {
            self.temperature = temperature
            self.tint = tint
        }
    }

    /// Edge length (preview pixels) of the square the pipette averages.
    static let pickSize: CGFloat = 9
    /// Long edge (pixels) the photo is reduced to for auto white balance.
    static let autoSampleSize: CGFloat = 96
    /// Channels at or above this count as clipped and are left out of auto white balance.
    static let clippedLevel: Float = 0.98
    /// Pixels darker than this (luminance) carry mostly noise and are left out.
    static let darkLevel: Float = 0.005
    /// Chroma (OKLab) at which a pixel counts half for auto white balance: strongly coloured
    /// areas (a red wall, green grass) say little about the light and would pull the result.
    static let autoChromaWeight = 0.06
    /// Mask coverage up to which a pixel is left out of a mask's auto white balance.
    static let minimumCoverage = 0.05

    // MARK: Entry points

    /// White balance that makes the photo neutral grey at `point` (Core Image coordinates of the
    /// preview source after geometry, i.e. of the displayed image). `nil` outside the photo or
    /// on black.
    @concurrent
    public static func picked(recipe: EditRecipe, source: DecodedImage, at point: CGPoint) async -> Result? {
        picked(from: RenderPipeline().whiteBalanceInput(recipe, to: source.image), at: point)
    }

    /// Estimated white balance for the whole photo: a grey-world average that leaves out clipped,
    /// very dark and empty pixels and counts strongly coloured ones less. `nil` when too little
    /// of the photo is usable (e.g. completely black).
    @concurrent
    public static func auto(recipe: EditRecipe, source: DecodedImage) async -> Result? {
        auto(from: RenderPipeline().whiteBalanceInput(recipe, to: source.image), coverage: nil)
    }

    /// Local temperature and tint of mask `id` that make the photo neutral grey at `point`
    /// (coordinates of the displayed image), measured on the image as the mask's adjustments
    /// receive it (`RenderPipeline.localInput`). `pipeline` must be the one that renders the
    /// photo, so detected masks above this one are available.
    @concurrent
    public static func picked(
        mask id: UUID, recipe: EditRecipe, source: DecodedImage, pipeline: RenderPipeline, at point: CGPoint
    ) async -> Result? {
        guard let image = pipeline.localInput(recipe, mask: id, to: source.image) else { return nil }
        return picked(from: image, at: point)
    }

    /// Estimated local white balance of mask `id`: like `auto(recipe:source:)`, but on the image
    /// the mask's adjustments receive, and every pixel counts by how strongly the mask covers it.
    @concurrent
    public static func auto(
        mask id: UUID, recipe: EditRecipe, source: DecodedImage, pipeline: RenderPipeline
    ) async -> Result? {
        guard var mask = recipe.masks.first(where: { $0.id == id }),
            let image = pipeline.localInput(recipe, mask: id, to: source.image)
        else { return nil }
        // Opacity scales the effect, not where the mask is: weigh by the shape alone.
        mask.opacity = LocalAdjustmentMask.opacityRange.upperBound
        let coverage = pipeline.maskImage(for: mask, recipe: recipe, renderedExtent: image.extent)
        return auto(from: image, coverage: coverage)
    }

    private static func picked(from image: CIImage, at point: CGPoint) -> Result? {
        let half = pickSize / 2
        let area = CGRect(x: point.x - half, y: point.y - half, width: pickSize, height: pickSize)
            .intersection(image.extent)
        guard image.extent.contains(point), !area.isNull, !area.isEmpty else { return nil }
        let average = image.applyingFilter("CIAreaAverage", parameters: [kCIInputExtentKey: CIVector(cgRect: area)])
        let pixel = render(average, width: 1, height: 1)
        guard pixel.count == 4, pixel[3] > 0 else { return nil }
        // Area average of premultiplied colour: divide alpha out (soft edge of a straightened photo).
        let alpha = Double(pixel[3])
        return neutralizing(
            red: Double(pixel[0]) / alpha, green: Double(pixel[1]) / alpha, blue: Double(pixel[2]) / alpha)
    }

    /// `coverage` (greyscale, same extent as `image`) weights each pixel; `nil` counts all fully.
    private static func auto(from image: CIImage, coverage: CIImage?) -> Result? {
        let extent = image.extent
        guard extent.width > 0, extent.height > 0, !extent.isInfinite else { return nil }
        let scale = min(autoSampleSize / max(extent.width, extent.height), 1)
        let width = max(Int((extent.width * scale).rounded()), 1)
        let height = max(Int((extent.height * scale).rounded()), 1)
        let toSample =
            CGAffineTransform(translationX: -extent.minX, y: -extent.minY)
            .concatenating(CGAffineTransform(scaleX: CGFloat(width) / extent.width, y: CGFloat(height) / extent.height))
        let pixels = render(image.transformed(by: toSample), width: width, height: height)
        let weights = coverage.map { coverage in
            render(coverage.cropped(to: extent).transformed(by: toSample), width: width, height: height)
        }
        guard let average = weightedAverage(pixels, coverage: weights) else { return nil }
        return neutralizing(red: average.red, green: average.green, blue: average.blue)
    }

    // MARK: Estimation

    /// Grey-world average of RGBA pixels (premultiplied, linear), see `auto`. `coverage` holds
    /// RGBA pixels of a greyscale mask of the same size; its red channel weights each pixel, and
    /// pixels it barely covers are left out.
    static func weightedAverage(
        _ pixels: [Float], coverage: [Float]? = nil
    ) -> (red: Double, green: Double, blue: Double)? {
        var sum = (red: 0.0, green: 0.0, blue: 0.0)
        var totalWeight = 0.0
        var used = 0
        for index in stride(from: 0, to: pixels.count - 3, by: 4) {
            let alpha = pixels[index + 3]
            guard alpha >= 0.999 else { continue }  // empty or soft edge
            let covered = coverage.map { Double($0[index]) } ?? 1
            guard covered > minimumCoverage else { continue }
            let red = pixels[index], green = pixels[index + 1], blue = pixels[index + 2]
            guard max(red, green, blue) < clippedLevel else { continue }
            let luminance = 0.2126 * red + 0.7152 * green + 0.0722 * blue
            guard luminance > darkLevel, min(red, green, blue) > 0 else { continue }
            let lab = OKLab.fromLinearSRGB(Double(red), Double(green), Double(blue))
            let chroma = (lab.a * lab.a + lab.b * lab.b).squareRoot()
            let weight = covered / (1 + pow(chroma / autoChromaWeight, 2))
            sum.red += Double(red) * weight
            sum.green += Double(green) * weight
            sum.blue += Double(blue) * weight
            totalWeight += weight
            used += 1
        }
        // Fewer than 1 % usable pixels (of the photo, also for a mask): no reliable estimate.
        guard used > max(pixels.count / 4 / 100, 1), totalWeight > 0 else { return nil }
        return (sum.red / totalWeight, sum.green / totalWeight, sum.blue / totalWeight)
    }

    // MARK: Solving

    /// Temperature and tint that turn the linear sRGB colour (as it enters the white balance
    /// stage) into neutral grey, within the parameters' ranges. `nil` for black or negative input.
    ///
    /// Newton's method on (ln(R/G), ln(B/G)) → (0, 0), with the derivative measured by rendering
    /// small steps. Three colours are rendered per iteration in one call.
    static func neutralizing(red: Double, green: Double, blue: Double) -> Result? {
        let floor = 1e-5
        guard red > floor, green > floor, blue > floor else { return nil }
        let temperatureRange = ParameterDescriptor.descriptor(for: .temperature).range
        let tintRange = ParameterDescriptor.descriptor(for: .tint).range
        // The preview context works in half floats (about 3 significant digits), so the derivative
        // is measured over a few units and the result is accurate to a fraction of a slider step.
        let step = 4.0
        var current = Result(temperature: 0, tint: 0)

        for _ in 0..<16 {
            let candidates = [
                current,
                Result(temperature: current.temperature + step, tint: current.tint),
                Result(temperature: current.temperature, tint: current.tint + step),
            ]
            let outputs = balanced(red: red, green: green, blue: blue, candidates: candidates)
            guard outputs.count == 3 else { return nil }
            let residuals = outputs.map(Self.residual)
            let r0 = residuals[0]
            if abs(r0.0) < 1e-3 && abs(r0.1) < 1e-3 { break }
            // Jacobian columns: change of the residual per unit of temperature and of tint.
            let j11 = (residuals[1].0 - r0.0) / step, j21 = (residuals[1].1 - r0.1) / step
            let j12 = (residuals[2].0 - r0.0) / step, j22 = (residuals[2].1 - r0.1) / step
            let determinant = j11 * j22 - j12 * j21
            guard abs(determinant) > 1e-12 else { return nil }
            var deltaTemperature = -(j22 * r0.0 - j12 * r0.1) / determinant
            var deltaTint = -(-j21 * r0.0 + j11 * r0.1) / determinant
            // Keep steps moderate where the response is far from linear.
            let largest = max(abs(deltaTemperature), abs(deltaTint))
            if largest > 40 {
                deltaTemperature *= 40 / largest
                deltaTint *= 40 / largest
            }
            let next = Result(
                temperature: min(
                    max(current.temperature + deltaTemperature, temperatureRange.lowerBound),
                    temperatureRange.upperBound),
                tint: min(max(current.tint + deltaTint, tintRange.lowerBound), tintRange.upperBound))
            if abs(next.temperature - current.temperature) < 1e-3, abs(next.tint - current.tint) < 1e-3 {
                current = next
                break
            }
            current = next
        }
        // Slider precision; avoids "-0".
        func tidy(_ value: Double) -> Double {
            let rounded = (value * 10).rounded() / 10; return rounded == 0 ? 0 : rounded
        }
        return Result(temperature: tidy(current.temperature), tint: tidy(current.tint))
    }

    /// How far a colour is from grey: (ln(R/G), ln(B/G)).
    private static func residual(_ rgb: (Double, Double, Double)) -> (Double, Double) {
        let g = max(rgb.1, 1e-9)
        return (log(max(rgb.0, 1e-9) / g), log(max(rgb.2, 1e-9) / g))
    }

    /// The colour after the white balance stage, once per candidate, rendered in one call.
    private static func balanced(
        red: Double, green: Double, blue: Double, candidates: [Result]
    ) -> [(Double, Double, Double)] {
        var bytes = [Float(red), Float(green), Float(blue), 1]
        let data = Data(bytes: &bytes, count: bytes.count * MemoryLayout<Float>.size)
        let patch = CIImage(
            bitmapData: data, bytesPerRow: 4 * MemoryLayout<Float>.size, size: CGSize(width: 1, height: 1),
            format: .RGBAf, colorSpace: RenderContext.workingColorSpace)
        let stage = WhiteBalanceStage()
        var row = CIImage.empty()
        for (index, candidate) in candidates.enumerated() {
            var recipe = EditRecipe()
            recipe.color.temperature = candidate.temperature
            recipe.color.tint = candidate.tint
            let balanced = stage.apply(to: patch, recipe: recipe)
                .transformed(by: CGAffineTransform(translationX: CGFloat(index), y: 0))
            row = balanced.composited(over: row)
        }
        let pixels = render(row, width: candidates.count, height: 1)
        guard pixels.count == candidates.count * 4 else { return [] }
        return (0..<candidates.count).map { index in
            (Double(pixels[index * 4]), Double(pixels[index * 4 + 1]), Double(pixels[index * 4 + 2]))
        }
    }

    /// Renders `width` × `height` pixels from the origin as linear RGBA floats.
    private static func render(_ image: CIImage, width: Int, height: Int) -> [Float] {
        var pixels = [Float](repeating: 0, count: width * height * 4)
        let origin = image.extent.isInfinite ? .zero : image.extent.origin
        RenderContext.shared.ciContext.render(
            image, toBitmap: &pixels, rowBytes: width * 4 * MemoryLayout<Float>.size,
            bounds: CGRect(x: origin.x, y: origin.y, width: CGFloat(width), height: CGFloat(height)),
            format: .RGBAf, colorSpace: RenderContext.workingColorSpace)
        return pixels
    }
}

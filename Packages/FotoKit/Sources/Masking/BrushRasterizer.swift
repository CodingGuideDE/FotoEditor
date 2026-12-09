import CoreGraphics
import CoreImage
import CoreImage.CIFilterBuiltins
import EditModel
import Foundation
import Synchronization
import os

/// Rasterizes brush strokes. Each stroke is drawn once as a hard-edged path on the CPU and
/// cached; softness (blur), flow and the combination of strokes happen on the GPU in Core Image.
/// While painting, only the stroke that is still growing is re-rasterized.
final class BrushRasterizer: Sendable {
    private struct Key: Hashable {
        let stroke: BrushMask.Stroke
        let width: Int
        let height: Int
    }

    /// Strokes are rasterized at most this large (long edge) and scaled to the image; the blur
    /// of soft brushes hides the upscaling, and it keeps painting fast on 50 MP photos.
    static let maxRasterSize: CGFloat = 2048

    private let capacity: Int
    private let cache = Mutex<(images: [Key: CGImage], order: [Key])>(([:], []))
    private static let logger = Logger(subsystem: "com.fotoeditor.app", category: "Masking")
    private static let linearGray = CGColorSpace(name: CGColorSpace.linearGray)

    init(capacity: Int) {
        self.capacity = capacity
    }

    func mask(for brush: BrushMask, in extent: CGRect) -> CIImage {
        var result = MaskRenderer.solid(0, in: extent)
        let longEdge = max(extent.width, extent.height)
        guard longEdge > 0 else { return result }
        let rasterScale = min(1, Self.maxRasterSize / longEdge)
        let rasterWidth = max(Int((extent.width * rasterScale).rounded()), 1)
        let rasterHeight = max(Int((extent.height * rasterScale).rounded()), 1)

        for stroke in brush.strokes where !stroke.points.isEmpty {
            guard let raster = raster(of: stroke, width: rasterWidth, height: rasterHeight) else { continue }
            let strokeImage = Self.softened(
                CIImage(cgImage: raster), stroke: stroke, rasterSize: CGSize(width: rasterWidth, height: rasterHeight),
                extent: extent, longEdge: longEdge)
            let amount = MaskRenderer.scaled(strokeImage, by: min(max(stroke.flow, 1), 100) / 100)
            if stroke.isEraser {
                result = MaskRenderer.multiply(result, MaskRenderer.inverted(amount))
            } else {
                // Screen = 1 − (1 − a)(1 − b): overlapping strokes build up towards 1, never past it.
                result = amount.applyingFilter("CIScreenBlendMode", parameters: [kCIInputBackgroundImageKey: result])
            }
            result = result.cropped(to: extent)
        }
        return result
    }

    // MARK: Rasterization

    /// Brush core radius and blur for the stroke's feather: a feathered brush has a smaller
    /// solid core and a Gaussian falloff, so its visible size stays close to `radius`.
    static func coreAndSigma(radiusPixels: CGFloat, feather: Double) -> (core: CGFloat, sigma: CGFloat) {
        let f = CGFloat(min(max(feather, 0), 100) / 100)
        return (radiusPixels * (1 - 0.5 * f), radiusPixels * 0.35 * f)
    }

    private static func softened(
        _ raster: CIImage, stroke: BrushMask.Stroke, rasterSize: CGSize, extent: CGRect, longEdge: CGFloat
    ) -> CIImage {
        let scaled = raster.transformed(
            by: CGAffineTransform(scaleX: extent.width / rasterSize.width, y: extent.height / rasterSize.height)
                .concatenating(CGAffineTransform(translationX: extent.minX, y: extent.minY)))
        let sigma = coreAndSigma(radiusPixels: stroke.radius / 100 * longEdge, feather: stroke.feather).sigma
        guard sigma >= 0.5 else { return scaled }
        let blur = CIFilter.gaussianBlur()
        blur.inputImage = scaled.clampedToExtent()
        blur.radius = Float(sigma)
        return (blur.outputImage ?? scaled).cropped(to: extent)
    }

    private func raster(of stroke: BrushMask.Stroke, width: Int, height: Int) -> CGImage? {
        let key = Key(stroke: stroke, width: width, height: height)
        if let cached = cache.withLock({ $0.images[key] }) {
            return cached
        }
        guard let image = Self.draw(stroke, width: width, height: height) else { return nil }
        cache.withLock { state in
            state.images[key] = image
            state.order.append(key)
            while state.order.count > capacity {
                state.images[state.order.removeFirst()] = nil
            }
        }
        return image
    }

    /// Hard-edged stroke path in a linear grey bitmap (no gamma, so 1 stays 1 in the pipeline).
    static func draw(_ stroke: BrushMask.Stroke, width: Int, height: Int) -> CGImage? {
        guard let space = linearGray,
            let context = CGContext(
                data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                bitmapInfo: CGImageAlphaInfo.none.rawValue)
        else {
            logger.error("Could not create brush raster context")
            return nil
        }
        let longEdge = CGFloat(max(width, height))
        let core = coreAndSigma(radiusPixels: stroke.radius / 100 * longEdge, feather: stroke.feather).core
        let points = stroke.points.map {
            // Normalized coordinates have a top-left origin; CoreGraphics' is bottom-left.
            CGPoint(x: $0.x * Double(width), y: (1 - $0.y) * Double(height))
        }
        context.setFillColor(gray: 1, alpha: 1)
        context.setStrokeColor(gray: 1, alpha: 1)
        if points.count == 1 {
            let point = points[0]
            context.fillEllipse(in: CGRect(x: point.x - core, y: point.y - core, width: 2 * core, height: 2 * core))
        } else {
            context.setLineWidth(2 * core)
            context.setLineCap(.round)
            context.setLineJoin(.round)
            context.addLines(between: points)
            context.strokePath()
        }
        return context.makeImage()
    }
}

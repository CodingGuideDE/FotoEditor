import CoreGraphics
import CoreImage
import CoreImage.CIFilterBuiltins
import EditModel
import Foundation
import Synchronization
import os

/// Rasterizes lasso masks: the outlines are filled on the CPU (cached), the feather is a
/// Gaussian blur on the GPU, so changing the feather never re-rasterizes.
final class LassoRasterizer: Sendable {
    private struct Key: Hashable {
        let regions: [LassoMask.Region]
        let width: Int
        let height: Int
    }

    /// Long edge of the raster; the outline is scaled to the image. Like brushes, this keeps
    /// drawing fast on large photos.
    static let maxRasterSize: CGFloat = 2048
    /// Blur radius (sigma) at feather 100, as a fraction of the image's long edge.
    static let maximumFeatherFraction: CGFloat = 0.02

    private let capacity: Int
    private let cache = Mutex<(images: [Key: CGImage], order: [Key])>(([:], []))
    private static let logger = Logger(subsystem: "com.fotoeditor.app", category: "Masking")
    private static let linearGray = CGColorSpace(name: CGColorSpace.linearGray)

    init(capacity: Int) {
        self.capacity = capacity
    }

    func mask(for lasso: LassoMask, in extent: CGRect) -> CIImage {
        let regions = lasso.regions.filter(\.enclosesArea)
        let longEdge = max(extent.width, extent.height)
        guard !regions.isEmpty, longEdge > 0 else { return MaskRenderer.solid(0, in: extent) }
        let rasterScale = min(1, Self.maxRasterSize / longEdge)
        let width = max(Int((extent.width * rasterScale).rounded()), 1)
        let height = max(Int((extent.height * rasterScale).rounded()), 1)
        guard let raster = raster(of: regions, width: width, height: height) else {
            return MaskRenderer.solid(0, in: extent)
        }
        let scaled = CIImage(cgImage: raster).transformed(
            by: CGAffineTransform(scaleX: extent.width / CGFloat(width), y: extent.height / CGFloat(height))
                .concatenating(CGAffineTransform(translationX: extent.minX, y: extent.minY)))
        let sigma = Self.sigma(feather: lasso.feather, longEdge: longEdge)
        guard sigma >= 0.5 else { return scaled.cropped(to: extent) }
        let blur = CIFilter.gaussianBlur()
        // Clamped: an outline drawn past the photo's border stays fully selected up to the border.
        blur.inputImage = scaled.clampedToExtent()
        blur.radius = Float(sigma)
        return (blur.outputImage ?? scaled).cropped(to: extent)
    }

    static func sigma(feather: Double, longEdge: CGFloat) -> CGFloat {
        let f = CGFloat(min(max(feather, LassoMask.featherRange.lowerBound), LassoMask.featherRange.upperBound))
        return f / LassoMask.featherRange.upperBound * maximumFeatherFraction * longEdge
    }

    private func raster(of regions: [LassoMask.Region], width: Int, height: Int) -> CGImage? {
        let key = Key(regions: regions, width: width, height: height)
        if let cached = cache.withLock({ $0.images[key] }) {
            return cached
        }
        guard let image = Self.draw(regions, width: width, height: height) else { return nil }
        cache.withLock { state in
            state.images[key] = image
            state.order.append(key)
            while state.order.count > capacity {
                state.images[state.order.removeFirst()] = nil
            }
        }
        return image
    }

    /// Fills the outlines in order (white = add, black = subtract) into a linear grey bitmap.
    static func draw(_ regions: [LassoMask.Region], width: Int, height: Int) -> CGImage? {
        guard let space = linearGray,
            let context = CGContext(
                data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                bitmapInfo: CGImageAlphaInfo.none.rawValue)
        else {
            logger.error("Could not create lasso raster context")
            return nil
        }
        context.setFillColor(gray: 0, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        for region in regions where region.enclosesArea {
            // Normalized coordinates have a top-left origin; CoreGraphics' is bottom-left.
            let points = region.points.map { CGPoint(x: $0.x * Double(width), y: (1 - $0.y) * Double(height)) }
            context.beginPath()
            context.addLines(between: points)
            context.closePath()
            context.setFillColor(gray: region.isSubtracting ? 0 : 1, alpha: 1)
            // Non-zero winding: a self-crossing outline still fills everything it encircles.
            context.fillPath(using: .winding)
        }
        return context.makeImage()
    }
}

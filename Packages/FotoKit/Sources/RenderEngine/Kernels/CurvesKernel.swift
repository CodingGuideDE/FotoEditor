import CoreImage
import EditModel
import Foundation

/// Swift wrapper for the `fotoCurves` Metal kernel (Shaders/Curves.metal).
enum CurvesKernel {
    /// Compiled once by `KernelLibrary`.
    static let kernel: CIKernel? = KernelLibrary.generalKernel(named: "fotoCurves")

    static func apply(_ curves: ParameterMapping.Curves, to image: CIImage) -> CIImage {
        guard !curves.isNeutral else { return image }
        guard let kernel else {
            KernelLibrary.logger.fault("fotoCurves kernel unavailable – curves skipped")
            return image
        }
        let lut = lookupImage(curves)
        let lutExtent = lut.extent
        let arguments: [Any] = [
            image, lut, Float(ParameterMapping.Curves.sampleCount),
            Float(curves.hasTone ? 1 : 0), Float(curves.hasColor ? 1 : 0),
        ]
        return kernel.apply(
            extent: image.extent,
            roiCallback: { index, rect in index == 0 ? rect : lutExtent },
            arguments: arguments) ?? image
    }

    /// `sampleCount` × 2 RGBA float image: row y = 0 tone (r, g, b), row y = 1 color curves
    /// (Core Image coordinates). No color space, so Core Image doesn't color-manage the values.
    static func lookupImage(_ curves: ParameterMapping.Curves) -> CIImage {
        let width = ParameterMapping.Curves.sampleCount
        var pixels = [Float](repeating: 0, count: width * 2 * 4)
        let identity = (0..<width).map { Double($0) / Double(width - 1) }
        func value(_ table: [Double], _ i: Int, neutral: Double) -> Float {
            Float(table.isEmpty ? neutral : table[i])
        }
        // Bitmap rows run top to bottom, Core Image's y axis bottom to top: the first bitmap
        // row is y = 1 (color curves), the second y = 0 (tone curves).
        for i in 0..<width {
            let tone = (width + i) * 4
            pixels[tone] = value(curves.red, i, neutral: identity[i])
            pixels[tone + 1] = value(curves.green, i, neutral: identity[i])
            pixels[tone + 2] = value(curves.blue, i, neutral: identity[i])
            pixels[tone + 3] = 1
            let color = i * 4
            pixels[color] = value(curves.hueShift, i, neutral: 0)
            pixels[color + 1] = value(curves.hueSaturation, i, neutral: 1)
            pixels[color + 2] = value(curves.hueLuminance, i, neutral: 0)
            pixels[color + 3] = value(curves.luminanceSaturation, i, neutral: 1)
        }
        let data = pixels.withUnsafeBufferPointer { Data(buffer: $0) }
        return CIImage(
            bitmapData: data, bytesPerRow: width * 4 * MemoryLayout<Float>.size,
            size: CGSize(width: width, height: 2), format: .RGBAf, colorSpace: nil)
    }
}

import CoreGraphics
import CoreImage
import Foundation

/// Colors the clipped areas of the rendered photo (`fotoClipping`, Shaders/Clipping.metal) for the
/// canvas. Display only: never part of the pipeline or the export.
public enum ClippingOverlay {
    /// Compiled once by `KernelLibrary`.
    static let kernel: CIColorKernel? = KernelLibrary.colorKernel(named: "fotoClipping")

    /// Linear values that encode to 255 and 0 in 8-bit sRGB, the histogram's end bins.
    static let highlightThreshold = linear(fromSRGB: 254.5 / 255)
    static let shadowThreshold = linear(fromSRGB: 0.5 / 255)

    /// `image` in the working space, clipped highlights in `highlightColor` and clipped shadows
    /// in `shadowColor` (any color space; alpha is ignored).
    public static func apply(to image: CIImage, highlightColor: CGColor, shadowColor: CGColor) -> CIImage {
        guard let kernel else {
            KernelLibrary.logger.fault("fotoClipping kernel unavailable – clipping overlay skipped")
            return image
        }
        let arguments: [Any] = [
            image, Float(highlightThreshold), Float(shadowThreshold), vector(highlightColor), vector(shadowColor),
        ]
        return kernel.apply(extent: image.extent, arguments: arguments) ?? image
    }

    /// `color` in the linear working space.
    private static func vector(_ color: CGColor) -> CIVector {
        let converted =
            color.converted(to: RenderContext.workingColorSpace, intent: .defaultIntent, options: nil) ?? color
        let c = converted.components ?? [0, 0, 0, 1]
        guard c.count >= 3 else { return CIVector(x: c.first ?? 0, y: c.first ?? 0, z: c.first ?? 0, w: 1) }
        return CIVector(x: c[0], y: c[1], z: c[2], w: 1)
    }

    static func linear(fromSRGB value: Double) -> Double {
        value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
    }
}

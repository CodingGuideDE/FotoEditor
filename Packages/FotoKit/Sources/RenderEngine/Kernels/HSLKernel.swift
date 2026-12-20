import CoreImage
import EditModel
import Foundation

/// Swift wrapper for the `fotoHSL` Metal kernel (Shaders/HSL.metal).
enum HSLKernel {
    /// Compiled once by `KernelLibrary`.
    static let kernel: CIColorKernel? = KernelLibrary.colorKernel(named: "fotoHSL")

    static func apply(_ hsl: ParameterMapping.HSL, to image: CIImage) -> CIImage {
        guard let kernel else {
            KernelLibrary.logger.fault("fotoHSL kernel unavailable – HSL skipped")
            return image
        }
        /// Bands 0–3 and 4–7 as two float4 arguments.
        func pair(_ values: [Double]) -> [CIVector] {
            precondition(values.count == 8, "HSL needs one value per band")
            return [
                CIVector(x: values[0], y: values[1], z: values[2], w: values[3]),
                CIVector(x: values[4], y: values[5], z: values[6], w: values[7]),
            ]
        }
        var arguments: [Any] = [image] + pair(hsl.hueShift) + pair(hsl.saturation) + pair(hsl.luminance)
        // Four range slots; unused ones get a zero effect, which the kernel skips.
        for slot in 0..<HSLAdjustments.maximumColorRanges {
            if slot < hsl.colorRanges.count {
                let range = hsl.colorRanges[slot]
                arguments += [
                    CIVector(x: range.lightness, y: range.chroma, z: range.hue, w: range.hueWidth),
                    CIVector(x: range.chromaWidth, y: range.lightnessWidth),
                    CIVector(x: range.hueShift, y: range.saturation, z: range.luminance),
                ]
            } else {
                arguments += [CIVector(x: 0, y: 0, z: 0, w: 0), CIVector(x: 1, y: 1), CIVector(x: 0, y: 0, z: 0)]
            }
        }
        return kernel.apply(extent: image.extent, arguments: arguments) ?? image
    }

    /// Compiled once by `KernelLibrary`.
    static let varianceKernel: CIKernel? = KernelLibrary.generalKernel(named: "fotoHSLVariance")

    /// Colour contrast within the bands and picked ranges (`fotoHSLVariance`): compares each pixel
    /// with a blurred copy whose radius is relative to the image's long edge.
    static func applyVariance(_ hsl: ParameterMapping.HSL, to image: CIImage) -> CIImage {
        guard hsl.hasVariance else { return image }
        guard let kernel = varianceKernel else {
            KernelLibrary.logger.fault("fotoHSLVariance kernel unavailable – HSL variance skipped")
            return image
        }
        let extent = image.extent
        guard !extent.isInfinite, !extent.isEmpty else { return image }
        let sigma = max(extent.width, extent.height) * ParameterMapping.HSL.varianceRadius
        let mean = image.clampedToExtent().applyingGaussianBlur(sigma: sigma).cropped(to: extent)
        let v = hsl.variance
        var arguments: [Any] = [
            image, mean, CIVector(x: v[0], y: v[1], z: v[2], w: v[3]), CIVector(x: v[4], y: v[5], z: v[6], w: v[7]),
        ]
        for slot in 0..<HSLAdjustments.maximumColorRanges {
            if slot < hsl.colorRanges.count {
                let range = hsl.colorRanges[slot]
                arguments += [
                    CIVector(x: range.lightness, y: range.chroma, z: range.hue, w: range.hueWidth),
                    CIVector(x: range.chromaWidth, y: range.lightnessWidth), Float(range.variance),
                ]
            } else {
                arguments += [CIVector(x: 0, y: 0, z: 0, w: 0), CIVector(x: 1, y: 1), Float(0)]
            }
        }
        return kernel.apply(extent: extent, roiCallback: { _, rect in rect }, arguments: arguments) ?? image
    }
}

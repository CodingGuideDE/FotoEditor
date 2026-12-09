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
}

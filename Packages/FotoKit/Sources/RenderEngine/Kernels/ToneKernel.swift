import CoreImage
import EditModel
import Foundation

/// Swift wrapper for the `fotoTone` Metal kernel (Shaders/Tone.metal).
enum ToneKernel {
    /// Compiled once by `KernelLibrary`.
    static let kernel: CIColorKernel? = KernelLibrary.colorKernel(named: "fotoTone")

    static func apply(_ tone: ParameterMapping.Tone, to image: CIImage) -> CIImage {
        guard let kernel else {
            KernelLibrary.logger.fault("fotoTone kernel unavailable – tone adjustments skipped")
            return image
        }
        let arguments: [Any] = [
            image,
            Float(tone.contrast),
            Float(tone.highlights),
            Float(tone.shadows),
            Float(tone.whites),
            Float(tone.blacks),
        ]
        return kernel.apply(extent: image.extent, arguments: arguments) ?? image
    }
}

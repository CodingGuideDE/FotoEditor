import CoreImage
import EditModel
import Foundation

/// Swift wrapper for the `fotoColor` Metal kernel (Shaders/Color.metal).
enum ColorKernel {
    /// Compiled once by `KernelLibrary`.
    static let kernel: CIColorKernel? = KernelLibrary.colorKernel(named: "fotoColor")

    static func apply(_ color: ParameterMapping.Color, to image: CIImage) -> CIImage {
        guard let kernel else {
            KernelLibrary.logger.fault("fotoColor kernel unavailable – color adjustments skipped")
            return image
        }
        let arguments: [Any] = [image, Float(color.saturation), Float(color.vibranceAmount)]
        return kernel.apply(extent: image.extent, arguments: arguments) ?? image
    }
}

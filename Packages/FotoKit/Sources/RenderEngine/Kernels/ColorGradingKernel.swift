import CoreImage
import EditModel
import Foundation

/// Swift wrapper for the `fotoColorGrading` Metal kernel (Shaders/ColorGrading.metal).
enum ColorGradingKernel {
    /// Compiled once by `KernelLibrary`.
    static let kernel: CIColorKernel? = KernelLibrary.colorKernel(named: "fotoColorGrading")

    static func apply(_ grading: ParameterMapping.Grading, to image: CIImage) -> CIImage {
        guard let kernel else {
            KernelLibrary.logger.fault("fotoColorGrading kernel unavailable – color grading skipped")
            return image
        }
        func vector(_ wheel: ParameterMapping.Grading.Wheel) -> CIVector {
            CIVector(x: wheel.a, y: wheel.b, z: wheel.lightness)
        }
        let arguments: [Any] = [
            image,
            vector(grading.shadows),
            vector(grading.midtones),
            vector(grading.highlights),
            vector(grading.global),
            CIVector(x: grading.shadowEdge, y: grading.highlightEdge, z: grading.transitionWidth),
        ]
        return kernel.apply(extent: image.extent, arguments: arguments) ?? image
    }
}

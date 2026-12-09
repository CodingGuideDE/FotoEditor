import CoreGraphics
import CoreImage
import CoreVideo
import EditModel
import Foundation
import Vision
import os

/// Finds subjects and people in a photo with Vision (PRODUCT_SPEC.md §7, mask types
/// "Motiv", "Person", "Hintergrund").
///
/// Synchronous and expensive (a few hundred milliseconds): never call it on the main actor.
/// Callers cache the result per photo (`MaskRenderer.setSegmentation`).
public enum SubjectSegmenter {
    /// Long edge Vision works on and the masks are stored at. Like lasso and brush rasters,
    /// masks are scaled to the photo; Vision's soft masks keep the edges smooth when scaled.
    public static let maxPixelSize: CGFloat = 2048

    public enum Error: Swift.Error {
        case cannotRenderInput
    }

    private static let logger = Logger(subsystem: "com.fotoeditor.app", category: "Masking")
    private static let signposter = OSSignposter(logger: logger)
    private static let sRGB = CGColorSpace(name: CGColorSpace.sRGB)

    /// Runs `detections` on `image` (the oriented photo, any size).
    public static func segment(
        _ image: CIImage, detections: Set<SubjectMask.Detection>, context: CIContext
    ) throws -> SubjectSegmentation {
        guard !detections.isEmpty else { return SubjectSegmentation() }
        let state = signposter.beginInterval("segment")
        defer { signposter.endInterval("segment", state) }

        let input = try visionInput(from: image, context: context)
        let handler = VNImageRequestHandler(cgImage: input, options: [:])
        var result: [SubjectMask.Detection: SubjectSegmentation.Objects] = [:]
        for detection in detections {
            result[detection] = try objects(detection, handler: handler, width: input.width, height: input.height)
        }
        return SubjectSegmentation(result)
    }

    /// The photo scaled to `maxPixelSize` as an 8-bit sRGB bitmap, which is what Vision expects.
    static func visionInput(from image: CIImage, context: CIContext) throws -> CGImage {
        let extent = image.extent
        guard !extent.isEmpty, !extent.isInfinite else { throw Error.cannotRenderInput }
        let scale = min(1, maxPixelSize / max(extent.width, extent.height))
        let width = max((extent.width * scale).rounded(), 1)
        let height = max((extent.height * scale).rounded(), 1)
        let scaled = image.transformed(by: CGAffineTransform(translationX: -extent.minX, y: -extent.minY))
            .transformed(by: CGAffineTransform(scaleX: width / extent.width, y: height / extent.height))
        let target = CGRect(x: 0, y: 0, width: width, height: height)
        guard let space = sRGB,
            let cgImage = context.createCGImage(
                scaled.clampedToExtent().cropped(to: target), from: target, format: .RGBA8, colorSpace: space)
        else { throw Error.cannotRenderInput }
        return cgImage
    }

    private static func objects(
        _ detection: SubjectMask.Detection, handler: VNImageRequestHandler, width: Int, height: Int
    ) throws -> SubjectSegmentation.Objects {
        let request: VNImageBasedRequest =
            switch detection {
            case .subjects: VNGenerateForegroundInstanceMaskRequest()
            case .people: VNGeneratePersonInstanceMaskRequest()
            }
        try handler.perform([request])
        guard let observation = request.results?.first as? VNInstanceMaskObservation else {
            // Nothing found is a valid result: the mask is simply empty.
            return SubjectSegmentation.Objects(width: width, height: height, planes: [])
        }
        var planes: [Data] = []
        for index in observation.allInstances {
            // Soft mask scaled to the input image (Vision refines the edges while scaling).
            let buffer = try observation.generateScaledMaskForImage(
                forInstances: IndexSet(integer: index), from: handler)
            if let plane = plane(from: buffer, width: width, height: height) {
                planes.append(plane)
            }
        }
        logger.debug("Vision found \(planes.count) objects (\(detection.rawValue))")
        return SubjectSegmentation.Objects(width: width, height: height, planes: planes)
    }

    /// Converts a one-component float mask to 8-bit rows. `nil` for an unexpected format or size.
    static func plane(from buffer: CVPixelBuffer, width: Int, height: Int) -> Data? {
        guard CVPixelBufferGetPixelFormatType(buffer) == kCVPixelFormatType_OneComponent32Float,
            CVPixelBufferGetWidth(buffer) == width, CVPixelBufferGetHeight(buffer) == height
        else {
            logger.error("Unexpected mask buffer from Vision")
            return nil
        }
        CVPixelBufferLockBaseAddress(buffer, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(buffer, .readOnly) }
        guard let base = CVPixelBufferGetBaseAddress(buffer) else { return nil }
        let bytesPerRow = CVPixelBufferGetBytesPerRow(buffer)
        var plane = Data(count: width * height)
        plane.withUnsafeMutableBytes { (out: UnsafeMutableRawBufferPointer) in
            for y in 0..<height {
                let row = (base + y * bytesPerRow).assumingMemoryBound(to: Float.self)
                for x in 0..<width {
                    out[y * width + x] = UInt8((min(max(row[x], 0), 1) * 255).rounded())
                }
            }
        }
        return plane
    }
}

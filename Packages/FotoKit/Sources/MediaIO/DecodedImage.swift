import CoreGraphics
import CoreImage
import UniformTypeIdentifiers

/// A decoded source image, oriented "up", in Core Image's working pipeline.
public struct DecodedImage: @unchecked Sendable {
    // CIImage is immutable and thread-safe; the SDK just doesn't mark it Sendable.
    public let image: CIImage
    public let isRAW: Bool
    /// Pixel size of the full-resolution, oriented original.
    public let originalPixelSize: CGSize
    /// The detected file type (from the file's content, not just its extension).
    public let contentType: UTType
    /// The camera's white balance in Kelvin for RAW files (`CIRAWFilter.neutralTemperature` as
    /// decoded), `nil` for other formats. The Color panel shows Kelvin relative to it.
    public var asShotTemperature: Double? = nil

    public init(
        image: CIImage, isRAW: Bool, originalPixelSize: CGSize, contentType: UTType, asShotTemperature: Double? = nil
    ) {
        self.image = image
        self.isRAW = isRAW
        self.originalPixelSize = originalPixelSize
        self.contentType = contentType
        self.asShotTemperature = asShotTemperature
    }
}

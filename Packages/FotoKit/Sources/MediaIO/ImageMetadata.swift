import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Header information about an image file, read without decoding pixels.
///
/// Used by the library import (sorting, filters) and the info panel. Cheap enough to call
/// for thousands of files.
public struct ImageMetadata: Sendable, Hashable {
    public let contentType: UTType
    public let isRAW: Bool
    /// Pixel size after applying the EXIF orientation (what the user sees).
    public let pixelSize: CGSize
    /// EXIF orientation, 1…8 (1 = up).
    public let orientation: UInt32
    public let bitsPerComponent: Int?
    public let hasAlpha: Bool
    /// Name of the embedded ICC profile, e.g. "Display P3".
    public let colorProfileName: String?
    public let cameraMake: String?
    public let cameraModel: String?
    public let lensModel: String?
    /// `DateTimeOriginal`, using `OffsetTimeOriginal` when present, otherwise the local time zone.
    public let captureDate: Date?
    /// Aperture, e.g. 2.8.
    public let fNumber: Double?
    /// Shutter speed in seconds, e.g. 0.004 for 1/250 s.
    public let exposureTime: Double?
    public let iso: Int?
    /// Focal length in millimetres, as recorded (not 35 mm equivalent).
    public let focalLength: Double?

    /// Camera as shown to users, e.g. "Canon EOS R5". Avoids "Canon Canon EOS R5".
    public var cameraName: String? {
        guard let cameraModel else { return cameraMake }
        guard let cameraMake, !cameraModel.localizedCaseInsensitiveContains(cameraMake) else { return cameraModel }
        return "\(cameraMake) \(cameraModel)"
    }

    /// Reads the metadata of the primary image in `url`.
    public static func read(from url: URL) throws -> ImageMetadata {
        guard let contentType = SupportedFormats.contentType(of: url) else {
            throw ImageLoadingError.unsupportedFormat(url.lastPathComponent)
        }
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
            let properties = ImageProperties(source: source)
        else {
            throw ImageLoadingError.unreadable(url.lastPathComponent)
        }
        return ImageMetadata(contentType: contentType, properties: properties)
    }

    init(contentType: UTType, properties: ImageProperties) {
        self.contentType = contentType
        self.isRAW = SupportedFormats.isRAW(contentType)
        self.pixelSize = properties.orientedPixelSize
        self.orientation = properties.orientation
        self.bitsPerComponent = properties.bitsPerComponent
        self.hasAlpha = properties.hasAlpha
        self.colorProfileName = properties.colorProfileName
        self.cameraMake = properties.cameraMake
        self.cameraModel = properties.cameraModel
        self.lensModel = properties.lensModel
        self.captureDate = properties.captureDate
        self.fNumber = properties.fNumber
        self.exposureTime = properties.exposureTime
        self.iso = properties.iso
        self.focalLength = properties.focalLength
    }
}

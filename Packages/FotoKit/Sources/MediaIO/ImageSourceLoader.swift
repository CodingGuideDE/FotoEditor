import CoreImage
import Foundation
import ImageIO
import UniformTypeIdentifiers
import os

/// Decodes images from disk. RAW files go through `CIRAWFilter`, everything else through ImageIO.
///
/// All functions are synchronous and must be called off the main actor (e.g. from `RenderService`).
public enum ImageSourceLoader {
    private static let logger = Logger(subsystem: "com.fotoeditor.app", category: "MediaIO")
    private static let signposter = OSSignposter(logger: logger)

    /// Decodes `url`. When `maxPixelSize` is set, the long edge is limited to that size
    /// (used for previews); `nil` decodes at full resolution (used for export).
    public static func decode(url: URL, maxPixelSize: CGFloat? = nil) throws -> DecodedImage {
        let state = signposter.beginInterval("decode")
        defer { signposter.endInterval("decode", state) }

        let type = try importableType(of: url)
        if SupportedFormats.isRAW(type) {
            return try decodeRAW(url: url, type: type, maxPixelSize: maxPixelSize)
        }
        return try decodeBitmap(url: url, type: type, maxPixelSize: maxPixelSize)
    }

    /// Fast first preview: the thumbnail embedded in the file (the JPEG preview in RAW files,
    /// the EXIF thumbnail in JPEG/HEIC). Falls back to a downsampled decode when the file has
    /// none. The result may be smaller than `maxPixelSize` and, for RAW, reflects the camera's
    /// own rendering — show it only until `decode(url:maxPixelSize:)` has finished.
    public static func embeddedPreview(url: URL, maxPixelSize: CGFloat) throws -> DecodedImage {
        let state = signposter.beginInterval("decode.embeddedPreview")
        defer { signposter.endInterval("decode.embeddedPreview", state) }

        let type = try importableType(of: url)
        let (source, properties) = try openSource(url: url)
        let thumbnail = try embeddedThumbnail(of: source, properties: properties, url: url, maxPixelSize: maxPixelSize)
        return DecodedImage(
            image: CIImage(cgImage: thumbnail), isRAW: SupportedFormats.isRAW(type),
            originalPixelSize: properties.orientedPixelSize, contentType: type)
    }

    /// Small, oriented bitmap for library thumbnails: the embedded preview when present,
    /// otherwise a downsampled decode. Never decodes RAW data, so it stays fast for grids.
    public static func thumbnail(url: URL, maxPixelSize: CGFloat) throws -> CGImage {
        let state = signposter.beginInterval("decode.thumbnail")
        defer { signposter.endInterval("decode.thumbnail", state) }

        _ = try importableType(of: url)
        let (source, properties) = try openSource(url: url)
        return try embeddedThumbnail(of: source, properties: properties, url: url, maxPixelSize: maxPixelSize)
    }

    // MARK: - Private

    /// Detects the file type from its content and checks that it can be imported.
    private static func importableType(of url: URL) throws -> UTType {
        let name = url.lastPathComponent
        guard let type = SupportedFormats.contentType(of: url) else {
            // A known image extension whose content cannot be parsed is damaged, not unsupported.
            if let extensionType = UTType(filenameExtension: url.pathExtension),
                SupportedFormats.canImport(extensionType)
            {
                logger.error("Could not parse image header: \(url.path, privacy: .private)")
                throw ImageLoadingError.unreadable(name)
            }
            throw ImageLoadingError.unsupportedFormat(name)
        }
        guard SupportedFormats.canImport(type) else {
            throw ImageLoadingError.unsupportedFormat(name)
        }
        return type
    }

    private static func openSource(url: URL) throws -> (CGImageSource, ImageProperties) {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
            let properties = ImageProperties(source: source)
        else {
            throw ImageLoadingError.unreadable(url.lastPathComponent)
        }
        return (source, properties)
    }

    private static func embeddedThumbnail(
        of source: CGImageSource, properties: ImageProperties, url: URL, maxPixelSize: CGFloat
    ) throws -> CGImage {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageIfAbsent: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize,
        ]
        guard
            let thumbnail = CGImageSourceCreateThumbnailAtIndex(
                source, properties.primaryIndex, options as CFDictionary)
        else {
            throw ImageLoadingError.unreadable(url.lastPathComponent)
        }
        return thumbnail
    }

    private static func decodeRAW(url: URL, type: UTType, maxPixelSize: CGFloat?) throws -> DecodedImage {
        // CIRAWFilter is not thread-safe; a fresh instance per decode keeps this function reentrant.
        guard let filter = CIRAWFilter(imageURL: url) else {
            throw rawError(for: url)
        }
        let native = filter.nativeSize
        let oriented = filter.orientation.rawValue >= 5 ? CGSize(width: native.height, height: native.width) : native
        if let maxPixelSize, max(native.width, native.height) > maxPixelSize {
            filter.scaleFactor = Float(maxPixelSize / max(native.width, native.height))
        }
        guard let image = filter.outputImage else {
            throw rawError(for: url)
        }
        // Read before any change: without one, the filter decodes with the camera's white balance.
        let asShot = Double(filter.neutralTemperature)
        return DecodedImage(
            image: image, isRAW: true, originalPixelSize: oriented, contentType: type,
            asShotTemperature: asShot > 0 ? asShot : nil)
    }

    /// Names the camera when possible, so users know the camera (not the file) is the problem.
    private static func rawError(for url: URL) -> ImageLoadingError {
        let name = url.lastPathComponent
        guard let metadata = try? ImageMetadata.read(from: url), let camera = metadata.cameraName else {
            logger.error("CIRAWFilter failed for \(url.path, privacy: .private)")
            return .unreadable(name)
        }
        logger.error("CIRAWFilter does not support camera \(camera, privacy: .public)")
        return .unsupportedCamera(fileName: name, camera: camera)
    }

    private static func decodeBitmap(url: URL, type: UTType, maxPixelSize: CGFloat?) throws -> DecodedImage {
        let (source, properties) = try openSource(url: url)
        let originalSize = properties.orientedPixelSize

        if let maxPixelSize, max(properties.pixelWidth, properties.pixelHeight) > maxPixelSize {
            // Thumbnail path: fast, memory-friendly, already oriented.
            let options: [CFString: Any] = [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: maxPixelSize,
                kCGImageSourceShouldCacheImmediately: true,
            ]
            guard
                let thumbnail = CGImageSourceCreateThumbnailAtIndex(
                    source, properties.primaryIndex, options as CFDictionary)
            else {
                throw ImageLoadingError.unreadable(url.lastPathComponent)
            }
            return DecodedImage(
                image: CIImage(cgImage: thumbnail), isRAW: false, originalPixelSize: originalSize, contentType: type)
        }

        // Full resolution keeps the source bit depth (16-bit PNG/TIFF, 10-bit HEIC) for the float pipeline.
        let image = CIImage(
            cgImageSource: source, index: properties.primaryIndex,
            options: [.applyOrientationProperty: true])
        guard !image.extent.isEmpty, !image.extent.isInfinite else {
            throw ImageLoadingError.unreadable(url.lastPathComponent)
        }
        return DecodedImage(image: image, isRAW: false, originalPixelSize: originalSize, contentType: type)
    }
}

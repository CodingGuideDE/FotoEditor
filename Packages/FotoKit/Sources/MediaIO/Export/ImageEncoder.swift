import CoreImage
import Foundation
import ImageIO
import os

public enum ExportError: Error, LocalizedError, Equatable {
    case renderFailed
    case encodingFailed(format: String)
    case cannotWrite(fileName: String)

    public var errorDescription: String? {
        switch self {
        case .renderFailed:
            String(localized: "The photo could not be rendered for export.", bundle: .module)
        case .encodingFailed(let format):
            String(localized: "The photo could not be saved as \(format).", bundle: .module)
        case .cannotWrite(let name):
            String(localized: "“\(name)” could not be written. Check that the folder is writable.", bundle: .module)
        }
    }
}

/// Writes a rendered `CIImage` to disk with resolved options. Never overwrites existing files.
public enum ImageEncoder {
    private static let logger = Logger(subsystem: "com.fotoeditor.app", category: "MediaIO")

    /// `image` must already have `options.pixelSize` (within rounding) and its origin anywhere.
    /// Writes to a temporary file first and moves it into place, so a failed export never
    /// leaves a half-written file at `destination`.
    public static func write(
        _ image: CIImage, context: CIContext, options: ResolvedExportOptions,
        metadata: [CFString: Any], to destination: URL
    ) throws {
        let bitmap = try render(image, context: context, options: options)

        var properties = metadata
        if options.format.isLossy {
            properties[kCGImageDestinationLossyCompressionQuality] = options.quality
        }
        if options.format.type == .tiff {
            var tiff = properties[kCGImagePropertyTIFFDictionary] as? [CFString: Any] ?? [:]
            tiff[kCGImagePropertyTIFFCompression] = 5  // LZW: lossless, widely supported
            properties[kCGImagePropertyTIFFDictionary] = tiff
        }

        let temporary = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString)
            .appendingPathExtension(options.format.fileExtension)
        defer { try? FileManager.default.removeItem(at: temporary) }

        guard
            let imageDestination = CGImageDestinationCreateWithURL(
                temporary as CFURL, options.format.type.identifier as CFString, 1, nil)
        else {
            throw ExportError.encodingFailed(format: options.format.displayName)
        }
        CGImageDestinationAddImage(imageDestination, bitmap, properties as CFDictionary)
        guard CGImageDestinationFinalize(imageDestination) else {
            logger.error("Encoding \(options.format.displayName, privacy: .public) failed")
            throw ExportError.encodingFailed(format: options.format.displayName)
        }

        do {
            // moveItem fails if the destination exists, which protects originals and earlier exports.
            try FileManager.default.moveItem(at: temporary, to: destination)
        } catch {
            logger.error("Moving export into place failed: \(error.localizedDescription, privacy: .public)")
            throw ExportError.cannotWrite(fileName: destination.lastPathComponent)
        }
    }

    /// Renders into an 8- or 16-bit bitmap in the target color space. Opaque images get no alpha
    /// channel, so PNG/TIFF don't store a useless fourth channel.
    private static func render(_ image: CIImage, context: CIContext, options: ResolvedExportOptions) throws -> CGImage {
        let width = Int(options.pixelSize.width)
        let height = Int(options.pixelSize.height)
        let isHigh = options.bitsPerComponent > 8
        let alphaInfo: CGImageAlphaInfo = options.hasAlpha ? .premultipliedLast : .noneSkipLast
        let bitmapInfo = alphaInfo.rawValue | (isHigh ? CGBitmapInfo.byteOrder16Little.rawValue : 0)

        guard
            let bitmapContext = CGContext(
                data: nil, width: width, height: height, bitsPerComponent: isHigh ? 16 : 8, bytesPerRow: 0,
                space: options.colorSpace, bitmapInfo: bitmapInfo),
            let data = bitmapContext.data
        else {
            throw ExportError.renderFailed
        }

        let origin = image.extent.origin
        let placed = image.transformed(by: CGAffineTransform(translationX: -origin.x, y: -origin.y))
        context.render(
            placed, toBitmap: data, rowBytes: bitmapContext.bytesPerRow,
            bounds: CGRect(x: 0, y: 0, width: width, height: height),
            format: isHigh ? .RGBA16 : .RGBA8, colorSpace: options.colorSpace)

        guard let cgImage = bitmapContext.makeImage() else {
            throw ExportError.renderFailed
        }
        return cgImage
    }
}

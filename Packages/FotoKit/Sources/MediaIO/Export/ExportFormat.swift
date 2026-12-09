import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// A file format the app can export, with what the format can hold.
///
/// Only formats that ImageIO lists **and** that pass a real encode probe are offered
/// (`available`): on some Macs ImageIO lists a type (e.g. AVIF) whose encoder then fails.
public struct ExportFormat: Sendable, Hashable, Identifiable {
    public let type: UTType
    public let displayName: String
    /// Lossy formats honor `ExportSettings.quality`.
    public let isLossy: Bool
    /// Bits per channel the format stores when given a high-bit-depth image (16, or 10 for HEIC/AVIF).
    /// `nil` when the format only stores 8 bits.
    public let highBitDepth: Int?
    /// Highest `kCGImageDestinationLossyCompressionQuality` the encoder accepts. Some encoders
    /// (AVIF on macOS 26) reject exactly 1.0 (lossless) but accept 0.9999.
    public private(set) var maximumQuality: Double = 1.0

    public var id: String { type.identifier }
    public var fileExtension: String { type.preferredFilenameExtension ?? "img" }
    public var supportsHighBitDepth: Bool { highBitDepth != nil }

    public static let jpeg = ExportFormat(type: .jpeg, displayName: "JPEG", isLossy: true, highBitDepth: nil)
    public static let heic = ExportFormat(type: .heic, displayName: "HEIC", isLossy: true, highBitDepth: 10)
    public static let png = ExportFormat(type: .png, displayName: "PNG", isLossy: false, highBitDepth: 16)
    public static let tiff = ExportFormat(type: .tiff, displayName: "TIFF", isLossy: false, highBitDepth: 16)

    /// Formats with known capabilities, in display order. Types this macOS doesn't know are skipped.
    static let known: [ExportFormat] = {
        var formats: [ExportFormat] = [.jpeg, .heic]
        if let avif = UTType("public.avif") {
            formats.append(ExportFormat(type: avif, displayName: "AVIF", isLossy: true, highBitDepth: 10))
        }
        if let jxl = UTType("public.jpeg-xl") {
            formats.append(ExportFormat(type: jxl, displayName: "JPEG XL", isLossy: true, highBitDepth: 16))
        }
        if let webp = UTType("org.webmproject.webp") {
            formats.append(ExportFormat(type: webp, displayName: "WebP", isLossy: true, highBitDepth: nil))
        }
        formats += [.png, .tiff]
        return formats
    }()

    init(type: UTType, displayName: String, isLossy: Bool, highBitDepth: Int?) {
        self.type = type
        self.displayName = displayName
        self.isLossy = isLossy
        self.highBitDepth = highBitDepth
    }

    /// Formats that can actually be written on this Mac, with their probed maximum quality.
    /// Computed once (runs a few tiny in-memory encodes per format).
    public static let available: [ExportFormat] = known.compactMap { format in
        guard SupportedFormats.exportTypes.contains(format.type), canEncode(format.type, quality: nil) else {
            return nil
        }
        var probed = format
        if format.isLossy, !canEncode(format.type, quality: 1.0) {
            probed.maximumQuality = canEncode(format.type, quality: 0.9999) ? 0.9999 : 0.95
        }
        return probed
    }

    /// Encodes a 2×2 image in memory to find out whether the encoder really works.
    private static func canEncode(_ type: UTType, quality: Double?) -> Bool {
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
            let context = CGContext(
                data: nil, width: 2, height: 2, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue),
            let image = context.makeImage()
        else { return false }
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data, type.identifier as CFString, 1, nil) else {
            return false
        }
        let properties = quality.map { [kCGImageDestinationLossyCompressionQuality: $0] as CFDictionary }
        CGImageDestinationAddImage(destination, image, properties)
        return CGImageDestinationFinalize(destination) && data.length > 0
    }
}

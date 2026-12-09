import CoreGraphics
import Foundation
import ImageIO

/// What the encoder needs to know about the source to resolve "match source" settings.
public struct ExportSourceInfo: @unchecked Sendable {
    // CGColorSpace is an immutable CF type and safe to share.
    public let pixelSize: CGSize
    public let bitsPerComponent: Int?
    public let isRAW: Bool
    public let colorSpace: CGColorSpace?
    public let hasAlpha: Bool

    public init(pixelSize: CGSize, bitsPerComponent: Int?, isRAW: Bool, colorSpace: CGColorSpace?, hasAlpha: Bool) {
        self.pixelSize = pixelSize
        self.bitsPerComponent = bitsPerComponent
        self.isRAW = isRAW
        self.colorSpace = colorSpace
        self.hasAlpha = hasAlpha
    }

    /// Reads the source info from the file header without decoding pixels.
    public static func read(from url: URL) throws -> ExportSourceInfo {
        let metadata = try ImageMetadata.read(from: url)
        var colorSpace: CGColorSpace?
        if !metadata.isRAW, let source = CGImageSourceCreateWithURL(url as CFURL, nil) {
            // Creating the CGImage is lazy; pixels are only decoded when drawn.
            let index = CGImageSourceGetPrimaryImageIndex(source)
            colorSpace = CGImageSourceCreateImageAtIndex(source, index, nil)?.colorSpace
        }
        return ExportSourceInfo(
            pixelSize: metadata.pixelSize, bitsPerComponent: metadata.bitsPerComponent, isRAW: metadata.isRAW,
            colorSpace: colorSpace, hasAlpha: metadata.hasAlpha)
    }
}

/// The concrete values one export will be written with.
public struct ResolvedExportOptions: @unchecked Sendable {
    public let format: ExportFormat
    /// 8 or 16 bits per channel in the rendered bitmap. HEIC/AVIF store 16-bit bitmaps as 10 bit.
    public let bitsPerComponent: Int
    public let colorSpace: CGColorSpace
    public let pixelSize: CGSize
    public let hasAlpha: Bool
    public let quality: Double

    /// Bits per channel in the written file, e.g. 10 for a high-bit-depth HEIC.
    public var storedBitDepth: Int {
        bitsPerComponent > 8 ? (format.highBitDepth ?? 8) : 8
    }

    public var colorSpaceName: String {
        colorSpace.name.map { ResolvedExportOptions.displayName(of: $0 as String) } ?? "RGB"
    }

    public init(settings: ExportSettings, format: ExportFormat, source: ExportSourceInfo) {
        self.format = format
        self.quality = min(max(settings.quality, 0), format.maximumQuality)
        self.hasAlpha = source.hasAlpha && !format.isLossy
        self.bitsPerComponent = Self.resolveBitDepth(settings.bitDepth, format: format, source: source)
        self.colorSpace = Self.resolveColorSpace(settings.colorSpace, source: source)
        self.pixelSize = Self.resolvePixelSize(settings.size, source: source.pixelSize)
    }

    private static func resolveBitDepth(
        _ option: ExportSettings.BitDepth, format: ExportFormat, source: ExportSourceInfo
    ) -> Int {
        guard format.supportsHighBitDepth else { return 8 }
        switch option {
        case .eight: return 8
        case .high: return 16
        case .matchSource: return source.isRAW || (source.bitsPerComponent ?? 8) > 8 ? 16 : 8
        }
    }

    private static func resolveColorSpace(_ option: ExportSettings.ColorSpaceOption, source: ExportSourceInfo)
        -> CGColorSpace
    {
        let name: CFString
        switch option {
        case .sRGB: name = CGColorSpace.sRGB
        case .displayP3: name = CGColorSpace.displayP3
        case .adobeRGB: name = CGColorSpace.adobeRGB1998
        case .proPhotoRGB: name = CGColorSpace.rommrgb
        case .matchSource:
            if let space = source.colorSpace, isEmbeddable(space) {
                return space
            }
            // RAW has no output profile; Display P3 keeps most of its gamut without 16-bit banding risks.
            name = source.isRAW ? CGColorSpace.displayP3 : CGColorSpace.sRGB
        }
        guard let space = CGColorSpace(name: name) else {
            preconditionFailure("Built-in color space \(name) unavailable")
        }
        return space
    }

    /// Plain RGB profiles only: grayscale, CMYK, linear/extended (HDR) spaces fall back to a standard space.
    private static func isEmbeddable(_ space: CGColorSpace) -> Bool {
        space.model == .rgb && !CGColorSpaceUsesExtendedRange(space) && space.copyICCData() != nil
            && !space.isHDR()
    }

    private static func resolvePixelSize(_ option: ExportSettings.Size, source: CGSize) -> CGSize {
        let scale: Double
        switch option {
        case .original:
            scale = 1
        case .longEdge(let edge):
            scale = min(1, Double(max(edge, 1)) / Double(max(source.width, source.height, 1)))
        case .percent(let percent):
            scale = Double(min(max(percent, 1), 100)) / 100
        }
        return CGSize(
            width: max(1, (source.width * scale).rounded()),
            height: max(1, (source.height * scale).rounded()))
    }

    private static func displayName(of colorSpaceName: String) -> String {
        switch colorSpaceName as CFString {
        case CGColorSpace.sRGB: "sRGB"
        case CGColorSpace.displayP3: "Display P3"
        case CGColorSpace.adobeRGB1998: "Adobe RGB (1998)"
        case CGColorSpace.rommrgb: "ProPhoto RGB"
        default: colorSpaceName.replacingOccurrences(of: "kCGColorSpace", with: "")
        }
    }
}

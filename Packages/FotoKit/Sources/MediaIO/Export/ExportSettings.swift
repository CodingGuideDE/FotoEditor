import Foundation

/// Format-independent export options (PRODUCT_SPEC.md §12).
///
/// The same settings apply to every selected format, so a photo exported as JPEG, HEIC
/// and TIFF at once gets the same resolution, color space and (where the format allows)
/// bit depth. `ResolvedExportOptions` turns these into the concrete values per format.
public struct ExportSettings: Codable, Sendable, Hashable {
    public enum BitDepth: String, Codable, Sendable, CaseIterable {
        /// High bit depth when the source has it (RAW, 16-bit TIFF/PNG, 10-bit HEIC), else 8 bit.
        case matchSource
        case eight
        /// The highest the format can store (16 bit, 10 bit for HEIC/AVIF).
        case high
    }

    public enum ColorSpaceOption: String, Codable, Sendable, CaseIterable {
        /// The source's embedded profile; Display P3 for RAW files.
        case matchSource
        case sRGB
        case displayP3
        case adobeRGB
        case proPhotoRGB
    }

    public enum Size: Codable, Sendable, Hashable {
        case original
        /// Long edge in pixels. Never upscales.
        case longEdge(Int)
        /// 1…100 % of the original.
        case percent(Int)
    }

    public enum MetadataPolicy: String, Codable, Sendable, CaseIterable {
        case all
        case withoutLocation
        case none
    }

    /// Compression quality for lossy formats, 0…1. 1 = least compression.
    public var quality: Double = 1.0
    public var bitDepth: BitDepth = .matchSource
    public var colorSpace: ColorSpaceOption = .matchSource
    public var size: Size = .original
    public var metadata: MetadataPolicy = .all

    public init() {}
}

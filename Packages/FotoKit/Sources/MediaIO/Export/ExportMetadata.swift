import Foundation
import ImageIO

/// Builds the metadata written into exported files from the source file's metadata.
///
/// Only well-understood dictionaries are copied (TIFF, EXIF, EXIF aux, GPS, IPTC). Maker
/// notes, RAW/DNG dictionaries and embedded thumbnails are dropped. The orientation is
/// always "up" because the pixels are already rotated.
public enum ExportMetadata {
    public static let softwareName = "FotoEditor"

    // Computed (not stored): CFString arrays are not Sendable.
    private static var copiedDictionaries: [CFString] {
        [
            kCGImagePropertyTIFFDictionary,
            kCGImagePropertyExifDictionary,
            kCGImagePropertyExifAuxDictionary,
            kCGImagePropertyGPSDictionary,
            kCGImagePropertyIPTCDictionary,
        ]
    }

    /// IPTC fields that describe where the photo was taken.
    private static var iptcLocationKeys: [CFString] {
        [
            kCGImagePropertyIPTCCity,
            kCGImagePropertyIPTCSubLocation,
            kCGImagePropertyIPTCProvinceState,
            kCGImagePropertyIPTCCountryPrimaryLocationCode,
            kCGImagePropertyIPTCCountryPrimaryLocationName,
        ]
    }

    /// Metadata properties for `CGImageDestinationAddImage`, filtered by `policy`.
    public static func properties(from url: URL, policy: ExportSettings.MetadataPolicy) -> [CFString: Any] {
        guard policy != .none,
            let source = CGImageSourceCreateWithURL(url as CFURL, nil),
            CGImageSourceGetCount(source) > 0,
            let original = CGImageSourceCopyPropertiesAtIndex(source, CGImageSourceGetPrimaryImageIndex(source), nil)
                as? [CFString: Any]
        else {
            return policy == .none ? [kCGImagePropertyOrientation: 1] : [:]
        }
        return filtered(original, policy: policy)
    }

    static func filtered(_ original: [CFString: Any], policy: ExportSettings.MetadataPolicy) -> [CFString: Any] {
        var result: [CFString: Any] = [kCGImagePropertyOrientation: 1]
        guard policy != .none else { return result }

        for key in copiedDictionaries {
            guard var dictionary = original[key] as? [CFString: Any] else { continue }
            switch key {
            case kCGImagePropertyTIFFDictionary:
                dictionary[kCGImagePropertyTIFFOrientation] = 1
                dictionary[kCGImagePropertyTIFFSoftware] = softwareName
            case kCGImagePropertyExifDictionary:
                // ImageIO writes the real dimensions; stale values from the source would be wrong after resizing.
                dictionary[kCGImagePropertyExifPixelXDimension] = nil
                dictionary[kCGImagePropertyExifPixelYDimension] = nil
            case kCGImagePropertyGPSDictionary:
                if policy == .withoutLocation { continue }
            case kCGImagePropertyIPTCDictionary:
                dictionary[kCGImagePropertyIPTCImageOrientation] = nil
                if policy == .withoutLocation {
                    for locationKey in iptcLocationKeys { dictionary[locationKey] = nil }
                }
            default:
                break
            }
            if !dictionary.isEmpty {
                result[key] = dictionary
            }
        }
        return result
    }
}

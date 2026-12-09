import CoreGraphics
import Foundation
import ImageIO

/// Typed view on the ImageIO property dictionary of a file's primary image.
///
/// Keeps all `kCGImageProperty…` lookups in one place so loader and metadata agree.
struct ImageProperties {
    /// Index of the image the user means: HEIC containers can hold several images
    /// (e.g. depth or bursts), GIFs several frames. Only the primary one is edited.
    let primaryIndex: Int
    let pixelWidth: CGFloat
    let pixelHeight: CGFloat
    let orientation: UInt32
    let bitsPerComponent: Int?
    let hasAlpha: Bool
    let colorProfileName: String?
    let cameraMake: String?
    let cameraModel: String?
    let lensModel: String?
    let captureDate: Date?
    let fNumber: Double?
    /// Seconds, e.g. 0.004 for 1/250 s.
    let exposureTime: Double?
    let iso: Int?
    /// Millimetres, as recorded (not 35 mm equivalent).
    let focalLength: Double?

    init?(source: CGImageSource) {
        guard CGImageSourceGetCount(source) > 0 else { return nil }
        let index = CGImageSourceGetPrimaryImageIndex(source)
        guard let properties = CGImageSourceCopyPropertiesAtIndex(source, index, nil) as? [CFString: Any],
            let width = properties[kCGImagePropertyPixelWidth] as? CGFloat,
            let height = properties[kCGImagePropertyPixelHeight] as? CGFloat
        else { return nil }

        let tiff = properties[kCGImagePropertyTIFFDictionary] as? [CFString: Any] ?? [:]
        let exif = properties[kCGImagePropertyExifDictionary] as? [CFString: Any] ?? [:]

        self.primaryIndex = index
        self.pixelWidth = width
        self.pixelHeight = height
        self.orientation = properties[kCGImagePropertyOrientation] as? UInt32 ?? 1
        self.bitsPerComponent = properties[kCGImagePropertyDepth] as? Int
        self.hasAlpha = properties[kCGImagePropertyHasAlpha] as? Bool ?? false
        self.colorProfileName = properties[kCGImagePropertyProfileName] as? String
        self.cameraMake = Self.trimmed(tiff[kCGImagePropertyTIFFMake])
        self.cameraModel = Self.trimmed(tiff[kCGImagePropertyTIFFModel])
        self.lensModel = Self.trimmed(exif[kCGImagePropertyExifLensModel])
        self.captureDate = Self.exifDate(
            exif[kCGImagePropertyExifDateTimeOriginal] as? String,
            offset: exif[kCGImagePropertyExifOffsetTimeOriginal] as? String)
        self.fNumber = Self.positive(exif[kCGImagePropertyExifFNumber])
        self.exposureTime = Self.positive(exif[kCGImagePropertyExifExposureTime])
        self.iso = (exif[kCGImagePropertyExifISOSpeedRatings] as? [NSNumber])?.first.map(\.intValue).flatMap {
            $0 > 0 ? $0 : nil
        }
        self.focalLength = Self.positive(exif[kCGImagePropertyExifFocalLength])
    }

    /// A positive number from the property dictionary, `nil` for missing or nonsense values.
    private static func positive(_ value: Any?) -> Double? {
        guard let number = (value as? NSNumber)?.doubleValue, number > 0, number.isFinite else { return nil }
        return number
    }

    /// EXIF orientations 5…8 swap width and height.
    var orientedPixelSize: CGSize {
        orientation >= 5
            ? CGSize(width: pixelHeight, height: pixelWidth)
            : CGSize(width: pixelWidth, height: pixelHeight)
    }

    private static func trimmed(_ value: Any?) -> String? {
        // EXIF strings are often NUL- or space-padded.
        let junk = CharacterSet.whitespacesAndNewlines.union(.controlCharacters)
        guard let string = (value as? String)?.trimmingCharacters(in: junk), !string.isEmpty
        else { return nil }
        return string
    }

    /// Parses EXIF "yyyy:MM:dd HH:mm:ss" with an optional "+hh:mm" offset (EXIF 2.31).
    static func exifDate(_ string: String?, offset: String?) -> Date? {
        guard let string else { return nil }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        if let offset, let zone = timeZone(fromOffset: offset) {
            formatter.timeZone = zone
        } else {
            // SPEC: without an offset the camera's local time is assumed to be the Mac's time zone.
            formatter.timeZone = .current
        }
        formatter.dateFormat = "yyyy:MM:dd HH:mm:ss"
        return formatter.date(from: string)
    }

    private static func timeZone(fromOffset offset: String) -> TimeZone? {
        let parts = offset.dropFirst().split(separator: ":")
        guard let sign = offset.first, sign == "+" || sign == "-", parts.count == 2,
            let hours = Int(parts[0]), let minutes = Int(parts[1])
        else { return nil }
        let seconds = (hours * 3600 + minutes * 60) * (sign == "-" ? -1 : 1)
        return TimeZone(secondsFromGMT: seconds)
    }
}

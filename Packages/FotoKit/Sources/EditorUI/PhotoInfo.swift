import Foundation
import MediaIO

/// The capture data line below the file name in the editor's toolbar,
/// e.g. "Canon EOS R5 · 35 mm · ƒ/2.8 · 1/250 s · ISO 200" (DESIGN_GUIDELINES.md §2.1).
// SPEC: PRODUCT_SPEC §9 plans a full EXIF panel (P1); this line is its short form.
enum PhotoInfo {
    static func summary(of metadata: ImageMetadata, locale: Locale = .current) -> String {
        summary(
            camera: metadata.cameraName, focalLength: metadata.focalLength, fNumber: metadata.fNumber,
            exposureTime: metadata.exposureTime, iso: metadata.iso, locale: locale)
    }

    /// The known values joined by " · "; empty when nothing is known.
    static func summary(
        camera: String?, focalLength: Double?, fNumber: Double?, exposureTime: Double?, iso: Int?,
        locale: Locale = .current
    ) -> String {
        var parts: [String] = []
        if let camera { parts.append(camera) }
        if let focalLength { parts.append("\(number(focalLength, locale: locale)) mm") }
        if let fNumber { parts.append("ƒ/\(number(fNumber, locale: locale))") }
        if let exposureTime { parts.append(exposure(exposureTime, locale: locale)) }
        if let iso { parts.append("ISO \(iso)") }
        return parts.joined(separator: " · ")
    }

    /// Shutter speed as photographers write it: "1/250 s" below a second, "2 s" or "0,5 s" above.
    static func exposure(_ seconds: Double, locale: Locale = .current) -> String {
        if seconds < 0.5 {
            return "1/\(Int((1 / seconds).rounded())) s"
        }
        return "\(number(seconds, locale: locale)) s"
    }

    private static func number(_ value: Double, locale: Locale) -> String {
        value.formatted(.number.precision(.fractionLength(0...1)).locale(locale))
    }
}

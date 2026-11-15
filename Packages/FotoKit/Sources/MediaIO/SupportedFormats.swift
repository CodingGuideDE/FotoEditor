import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Import and export formats, determined at runtime from ImageIO (see PRODUCT_SPEC.md §11).
public enum SupportedFormats {
    /// Every image type ImageIO can read, plus camera RAW (decoded through `CIRAWFilter`).
    ///
    /// Identifiers that are not images (e.g. `com.apple.atx`, `public.avis` image sequences)
    /// are filtered out because the editor works on single still images.
    public static let importTypes: [UTType] = {
        let identifiers = CGImageSourceCopyTypeIdentifiers() as? [String] ?? []
        var types = identifiers.compactMap(UTType.init).filter { $0.conforms(to: .image) }
        types.append(.rawImage)
        return Array(Set(types)).sorted { $0.identifier < $1.identifier }
    }()

    /// Every image type ImageIO can write on this system.
    public static let exportTypes: [UTType] = {
        let identifiers = CGImageDestinationCopyTypeIdentifiers() as? [String] ?? []
        return identifiers.compactMap(UTType.init).sorted { $0.identifier < $1.identifier }
    }()

    public static func isRAW(_ type: UTType) -> Bool {
        type.conforms(to: .rawImage)
    }

    /// Whether files of `type` can be imported. Cheap; does not touch the disk.
    public static func canImport(_ type: UTType) -> Bool {
        isRAW(type) || importTypes.contains { type.conforms(to: $0) }
    }

    /// Whether the file at `url` can be imported. Reads the file header, so a file with a
    /// wrong or missing extension is still recognized.
    public static func canImport(_ url: URL) -> Bool {
        guard let type = contentType(of: url) else { return false }
        return canImport(type)
    }

    /// The actual image type of the file at `url`.
    ///
    /// ImageIO sniffs the header (using the extension only as a hint), which fixes
    /// mislabeled files and ambiguous extensions such as `.raw` or `.orf`. Many RAW formats
    /// are TIFF containers, so when the extension names a RAW type and the header only says
    /// TIFF, the RAW type wins. Returns `nil` when the file is not a readable image.
    public static func contentType(of url: URL) -> UTType? {
        let extensionType = UTType(filenameExtension: url.pathExtension)
        let sniffedType = sniffType(of: url)

        if let extensionType, isRAW(extensionType), sniffedType == nil || sniffedType?.conforms(to: .tiff) == true {
            return extensionType
        }
        return sniffedType
    }

    private static func sniffType(of url: URL) -> UTType? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
            CGImageSourceGetStatus(source) != .statusInvalidData,
            CGImageSourceGetCount(source) > 0,
            let identifier = CGImageSourceGetType(source) as String?
        else { return nil }
        return UTType(identifier)
    }
}

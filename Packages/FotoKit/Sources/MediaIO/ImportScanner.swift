import Foundation
import UniformTypeIdentifiers
import os

/// Expands a user selection (files and folders from the open panel, drag & drop or
/// "Open With") into the list of image files to import.
///
/// - Folders are searched recursively. Hidden files and package contents are skipped, so a
///   dropped "Pictures" folder does not import the inside of a `.photoslibrary`.
/// - Files inside folders are filtered by their type (extension-based, no disk reads per file)
///   to keep scanning thousands of files fast. Explicitly selected files are sniffed, so a
///   photo with a wrong or missing extension still imports.
/// - Symbolic links inside folders are not followed (avoids cycles).
///
/// The caller must hold security-scoped access to the selected URLs (see `SecurityScopedAccess`).
/// Synchronous and potentially slow on large folders: call it off the main actor. It checks
/// for task cancellation between files.
public enum ImportScanner {
    private static let logger = Logger(subsystem: "com.fotoeditor.app", category: "MediaIO")
    private static let signposter = OSSignposter(logger: logger)

    private static let resourceKeys: [URLResourceKey] = [.isDirectoryKey, .isPackageKey, .contentTypeKey]

    public static func scan(_ urls: [URL]) throws -> ImportScanResult {
        let state = signposter.beginInterval("import.scan")
        defer { signposter.endInterval("import.scan", state) }

        var result = ImportScanResult()
        var seen = Set<String>()

        func add(_ url: URL) {
            let key = url.standardizedFileURL.resolvingSymlinksInPath().path
            if seen.insert(key).inserted {
                result.images.append(url)
            }
        }

        for url in urls {
            try Task.checkCancellation()
            let values = try? url.resourceValues(forKeys: Set(resourceKeys))
            guard let values else {
                result.skipped.append(url)
                continue
            }
            if values.isDirectory == true, values.isPackage != true {
                for file in try imageFiles(in: url) {
                    add(file)
                }
            } else if SupportedFormats.canImport(url) {
                add(url)
            } else {
                result.skipped.append(url)
            }
        }
        logger.info("Import scan found \(result.images.count) images, skipped \(result.skipped.count)")
        return result
    }

    /// Recursively lists importable files in `folder`, sorted by path with Finder's
    /// number-aware comparison, so the order is stable across runs.
    private static func imageFiles(in folder: URL) throws -> [URL] {
        guard
            let enumerator = FileManager.default.enumerator(
                at: folder,
                includingPropertiesForKeys: resourceKeys,
                options: [.skipsHiddenFiles, .skipsPackageDescendants],
                errorHandler: { url, error in
                    logger.error(
                        "Skipping unreadable item \(url.path, privacy: .private): \(error.localizedDescription, privacy: .public)"
                    )
                    return true
                })
        else { return [] }

        var files: [URL] = []
        for case let url as URL in enumerator {
            try Task.checkCancellation()
            guard let values = try? url.resourceValues(forKeys: Set(resourceKeys)),
                values.isDirectory != true,
                let type = values.contentType ?? UTType(filenameExtension: url.pathExtension),
                SupportedFormats.canImport(type)
            else { continue }
            files.append(url)
        }
        return files.sorted { $0.path.localizedStandardCompare($1.path) == .orderedAscending }
    }
}

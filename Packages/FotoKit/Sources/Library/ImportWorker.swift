import Foundation
import MediaIO
import UniformTypeIdentifiers
import os

/// Everything the catalog needs to insert one photo, gathered off the main actor.
struct ImportCandidate: Sendable, Equatable {
    var path: String
    var fileName: String
    var bookmarkData: Data
    var captureDate: Date?
    var isRAW: Bool
}

/// The disk-bound part of an import: scan the selection, create bookmarks, read capture dates.
enum ImportWorker {
    private static let logger = Logger(subsystem: "com.fotoeditor.app", category: "Library")

    /// Paths are standardized (symlinks resolved) so the same file is recognized across imports.
    static func normalizedPath(of url: URL) -> String {
        url.standardizedFileURL.resolvingSymlinksInPath().path
    }

    /// Scans `urls` (files and folders) and prepares candidates for files not in `knownPaths`.
    /// Runs synchronously; call it off the main actor. Cancellable between files.
    static func prepare(
        _ urls: [URL], knownPaths: Set<String>, bookmarks: any BookmarkCoding
    ) throws -> (candidates: [ImportCandidate], skipped: [URL]) {
        // Drag & drop and open-panel URLs are security-scoped; hold access for the whole scan,
        // because files inside a dropped folder inherit their access from the folder.
        let access = urls.map(SecurityScopedAccess.init)
        defer { withExtendedLifetime(access) {} }

        let scan = try ImportScanner.scan(urls)
        var skipped = scan.skipped
        var candidates: [ImportCandidate] = []
        var seen = knownPaths

        for url in scan.images {
            try Task.checkCancellation()
            let path = normalizedPath(of: url)
            guard seen.insert(path).inserted else { continue }
            do {
                let data = try bookmarks.bookmark(for: url)
                let metadata = try? ImageMetadata.read(from: url)
                let isRAW =
                    metadata?.isRAW
                    ?? UTType(filenameExtension: url.pathExtension).map(SupportedFormats.isRAW) ?? false
                candidates.append(
                    ImportCandidate(
                        path: path, fileName: url.lastPathComponent, bookmarkData: data,
                        captureDate: metadata?.captureDate, isRAW: isRAW))
            } catch {
                logger.error(
                    "Could not bookmark \(url.path, privacy: .private): \(error.localizedDescription, privacy: .public)"
                )
                skipped.append(url)
            }
        }
        return (candidates, skipped)
    }
}

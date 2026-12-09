import Foundation

/// Result of `PhotoLibrary.importPhotos(_:)`.
@MainActor
public struct ImportSummary {
    /// Newly added photos. Files that were already in the catalog are not included.
    public let added: [PhotoAsset]
    /// Explicitly selected files that are not importable images or could not be bookmarked.
    public let skipped: [URL]
}

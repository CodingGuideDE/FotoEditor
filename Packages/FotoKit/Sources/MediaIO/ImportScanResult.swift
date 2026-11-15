import Foundation

/// Outcome of `ImportScanner.scan(_:)`.
public struct ImportScanResult: Sendable, Equatable {
    /// Importable image files, deduplicated, in a stable order.
    public var images: [URL] = []
    /// Files the user selected explicitly that cannot be imported (unsupported or missing).
    /// Non-image files found inside folders are ignored silently and do not appear here.
    public var skipped: [URL] = []

    public init(images: [URL] = [], skipped: [URL] = []) {
        self.images = images
        self.skipped = skipped
    }
}

import CoreImage
import EditModel
import Foundation
import MediaIO

/// Owns decoding and caching of source images. Runs off the main actor.
///
/// Rendering itself happens on the GPU when the canvas draws: the canvas asks
/// `RenderPipeline` for a (cheap) Core Image graph of the latest recipe, which
/// naturally coalesces rapid slider changes to one render per display frame.
public actor RenderService {
    private struct SourceKey: Hashable {
        let url: URL
        let maxPixelSize: CGFloat?
    }

    private var cache: [SourceKey: DecodedImage] = [:]

    public init() {}

    /// Decodes (or returns the cached) preview source for `url`.
    public func previewSource(for url: URL, maxPixelSize: CGFloat) throws -> DecodedImage {
        let key = SourceKey(url: url, maxPixelSize: maxPixelSize)
        if let cached = cache[key] { return cached }
        let decoded = try ImageSourceLoader.decode(url: url, maxPixelSize: maxPixelSize)
        // M0: keep only the most recent photo to bound memory.
        cache = [key: decoded]
        return decoded
    }
}

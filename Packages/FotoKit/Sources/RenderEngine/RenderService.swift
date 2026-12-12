import CoreImage
import EditModel
import Foundation
import MediaIO
import os

/// Owns decoding and caching of source images. Runs off the main actor.
///
/// Rendering itself happens on the GPU when the canvas draws: the canvas asks
/// `RenderPipeline` for a (cheap) Core Image graph of the latest recipe, which
/// naturally coalesces rapid slider changes to one render per display frame.
///
/// Preview sources are **developed** here: a RAW preview (and any other lazily decoded image) is
/// rendered once into a half-float bitmap in the working space. Without this, the canvas' first
/// draw ran the RAW decode inside `startTask` on the main thread (measured ~320 ms for a 24 MP
/// NEF), which froze the open animation. With it the first draw takes a few milliseconds.
public actor RenderService {
    private struct SourceKey: Hashable {
        let url: URL
        let maxPixelSize: CGFloat?
    }

    private static let logger = Logger(subsystem: "com.fotoeditor.app", category: "RenderEngine")
    private static let signposter = OSSignposter(logger: logger)

    /// Decoded previews, least recently used first: the open photo and its neighbors.
    private var cache: [(key: SourceKey, image: DecodedImage)] = []
    /// Decodes in flight, so an open and a prefetch of the same photo share one decode.
    private var running: [SourceKey: Task<DecodedImage, any Error>] = [:]
    private let capacity: Int

    /// - Parameter capacity: How many decoded previews stay in memory (a 3072 px preview is
    ///   about 50 MB as half float): the open photo plus the ones `prefetch` loads.
    public init(capacity: Int = 3) {
        self.capacity = max(capacity, 1)
    }

    /// Decodes (or returns the cached) preview source for `url`, developed for the canvas.
    public func previewSource(for url: URL, maxPixelSize: CGFloat) async throws -> DecodedImage {
        let key = SourceKey(url: url, maxPixelSize: maxPixelSize)
        if let index = cache.firstIndex(where: { $0.key == key }) {
            let entry = cache.remove(at: index)
            cache.append(entry)
            return entry.image
        }
        let task = running[key] ?? start(key, priority: .userInitiated)
        let decoded = try await task.value
        running[key] = nil
        store(decoded, for: key)
        return decoded
    }

    /// Decodes `url` ahead of time so opening it later is instant (e.g. the neighbors of the open
    /// photo in the filmstrip). Returns when the decode is done, so callers can end their
    /// security-scoped access to the file then. Errors are ignored; opening reports them.
    public func prefetch(_ url: URL, maxPixelSize: CGFloat) async {
        let key = SourceKey(url: url, maxPixelSize: maxPixelSize)
        guard !cache.contains(where: { $0.key == key }) else { return }
        let task = running[key] ?? start(key, priority: .utility)
        let decoded = try? await task.value
        // An open may have picked up the same task and stored it already.
        guard running[key] != nil else { return }
        running[key] = nil
        if let decoded { store(decoded, for: key) }
    }

    /// Whether `url` is decoded and ready (tests and diagnostics).
    public func isCached(_ url: URL, maxPixelSize: CGFloat) -> Bool {
        cache.contains { $0.key == SourceKey(url: url, maxPixelSize: maxPixelSize) }
    }

    // MARK: Private

    private func start(_ key: SourceKey, priority: TaskPriority) -> Task<DecodedImage, any Error> {
        let task = Task.detached(priority: priority) {
            try Self.developed(ImageSourceLoader.decode(url: key.url, maxPixelSize: key.maxPixelSize))
        }
        running[key] = task
        return task
    }

    private func store(_ decoded: DecodedImage, for key: SourceKey) {
        cache.removeAll { $0.key == key }
        cache.append((key, decoded))
        if cache.count > capacity { cache.removeFirst(cache.count - capacity) }
    }

    /// `decoded` with its image rendered into memory, unless it already is a bitmap (the
    /// downsampled JPEG/HEIC previews are). Keeps values above 1 and wide colors (half float,
    /// extended linear working space).
    static func developed(_ decoded: DecodedImage) -> DecodedImage {
        let image = decoded.image
        guard image.cgImage == nil else { return decoded }
        let extent = image.extent
        guard !extent.isEmpty, !extent.isInfinite else { return decoded }
        let state = signposter.beginInterval("decode.develop")
        defer { signposter.endInterval("decode.develop", state) }
        guard
            let bitmap = RenderContext.shared.ciContext.createCGImage(
                image, from: extent, format: .RGBAh, colorSpace: RenderContext.workingColorSpace)
        else {
            logger.error("Developing the preview failed; the canvas decodes it on first draw")
            return decoded
        }
        var developed = CIImage(cgImage: bitmap)  // tagged with the working space by createCGImage
        // Previews start at the origin; only then is the result itself a bitmap (`cgImage`).
        if extent.origin != .zero {
            developed = developed.transformed(by: CGAffineTransform(translationX: extent.minX, y: extent.minY))
        }
        return DecodedImage(
            image: developed, isRAW: decoded.isRAW, originalPixelSize: decoded.originalPixelSize,
            contentType: decoded.contentType, asShotTemperature: decoded.asShotTemperature)
    }
}

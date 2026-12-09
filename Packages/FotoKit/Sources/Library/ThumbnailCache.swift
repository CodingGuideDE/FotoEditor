import CoreGraphics
import Foundation
import MediaIO
import os

/// In-memory cache of library thumbnails. Decoding runs concurrently off the main actor.
// TODO(M2): persist thumbnails on disk so large catalogs start instantly.
public actor ThumbnailCache {
    private struct Key: Hashable {
        let id: UUID
        let maxPixelSize: Int
    }

    private let bookmarks: any BookmarkCoding
    private let capacity: Int
    private var images: [Key: CGImage] = [:]
    /// Least recently used first.
    private var order: [Key] = []
    private static let logger = Logger(subsystem: "com.fotoeditor.app", category: "Library")

    public init(bookmarks: any BookmarkCoding = SecurityScopedBookmarks(), capacity: Int = 600) {
        self.bookmarks = bookmarks
        self.capacity = capacity
    }

    /// The thumbnail for the photo with `id`, decoded from the file behind `bookmarkData`.
    /// Returns `nil` when the file is missing or unreadable.
    public func thumbnail(id: UUID, bookmarkData: Data, maxPixelSize: CGFloat) async -> CGImage? {
        let key = Key(id: id, maxPixelSize: Int(maxPixelSize.rounded(.up)))
        if let cached = images[key] {
            touch(key)
            return cached
        }
        guard
            let image = await Self.decode(bookmarkData: bookmarkData, bookmarks: bookmarks, maxPixelSize: maxPixelSize)
        else { return nil }
        store(image, for: key)
        return image
    }

    @concurrent
    private static func decode(bookmarkData: Data, bookmarks: any BookmarkCoding, maxPixelSize: CGFloat) async
        -> CGImage?
    {
        do {
            let url = try bookmarks.resolve(bookmarkData).url
            let access = SecurityScopedAccess(url: url)
            return try withExtendedLifetime(access) {
                try ImageSourceLoader.thumbnail(url: url, maxPixelSize: maxPixelSize)
            }
        } catch {
            logger.error("Thumbnail failed: \(error.localizedDescription, privacy: .public)")
            return nil
        }
    }

    /// Drops the cached thumbnails of photos removed from the library.
    public func evict(ids: Set<UUID>) {
        guard !ids.isEmpty else { return }
        order.removeAll { ids.contains($0.id) }
        images = images.filter { !ids.contains($0.key.id) }
    }

    /// Number of cached thumbnails (all sizes); for tests.
    var count: Int { images.count }

    private func touch(_ key: Key) {
        if let index = order.firstIndex(of: key) {
            order.remove(at: index)
        }
        order.append(key)
    }

    private func store(_ image: CGImage, for key: Key) {
        images[key] = image
        touch(key)
        while order.count > capacity {
            images[order.removeFirst()] = nil
        }
    }
}

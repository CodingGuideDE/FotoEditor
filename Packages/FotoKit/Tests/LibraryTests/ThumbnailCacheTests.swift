import Foundation
import Testing

@testable import Library

struct ThumbnailCacheTests {
    private let files: TestFiles
    private let bookmarks = MockBookmarks()

    init() throws {
        files = try TestFiles()
    }

    @Test func thumbnailFitsRequestedSize() async throws {
        let url = try files.jpeg("big.jpg", width: 800, height: 400)
        let cache = ThumbnailCache(bookmarks: bookmarks)
        let image = try #require(
            await cache.thumbnail(id: UUID(), bookmarkData: try bookmarks.bookmark(for: url), maxPixelSize: 100))
        #expect(max(image.width, image.height) <= 100)
        #expect(image.width > image.height)
    }

    @Test func returnsCachedImageWhenFileIsGone() async throws {
        let url = try files.jpeg("cached.jpg")
        let id = UUID()
        let data = try bookmarks.bookmark(for: url)
        let cache = ThumbnailCache(bookmarks: bookmarks)
        let first = await cache.thumbnail(id: id, bookmarkData: data, maxPixelSize: 64)
        try FileManager.default.removeItem(at: url)
        let second = await cache.thumbnail(id: id, bookmarkData: data, maxPixelSize: 64)
        #expect(first != nil)
        #expect(first === second)
    }

    @Test func evictDropsAllSizesOfRemovedPhotosOnly() async throws {
        let cache = ThumbnailCache(bookmarks: bookmarks)
        let removed = UUID()
        let kept = UUID()
        let removedData = try bookmarks.bookmark(for: try files.jpeg("removed.jpg"))
        let keptData = try bookmarks.bookmark(for: try files.jpeg("kept.jpg"))
        _ = await cache.thumbnail(id: removed, bookmarkData: removedData, maxPixelSize: 32)
        _ = await cache.thumbnail(id: removed, bookmarkData: removedData, maxPixelSize: 64)
        _ = await cache.thumbnail(id: kept, bookmarkData: keptData, maxPixelSize: 32)
        #expect(await cache.count == 3)

        await cache.evict(ids: [removed])
        #expect(await cache.count == 1)
    }

    @Test func missingFileYieldsNil() async throws {
        let cache = ThumbnailCache(bookmarks: bookmarks)
        let data = Data(files.directory.appendingPathComponent("nope.jpg").path.utf8)
        #expect(await cache.thumbnail(id: UUID(), bookmarkData: data, maxPixelSize: 64) == nil)
    }

    @Test func evictsLeastRecentlyUsed() async throws {
        let urls = try (0..<3).map { try files.jpeg("\($0).jpg") }
        let ids = urls.map { _ in UUID() }
        let cache = ThumbnailCache(bookmarks: bookmarks, capacity: 2)
        for (id, url) in zip(ids, urls) {
            _ = await cache.thumbnail(id: id, bookmarkData: try bookmarks.bookmark(for: url), maxPixelSize: 32)
        }
        for url in urls { try FileManager.default.removeItem(at: url) }
        // The first one was evicted and its file is gone; the last two are still cached.
        #expect(await cache.thumbnail(id: ids[0], bookmarkData: Data(urls[0].path.utf8), maxPixelSize: 32) == nil)
        #expect(await cache.thumbnail(id: ids[2], bookmarkData: Data(urls[2].path.utf8), maxPixelSize: 32) != nil)
    }
}

import CoreImage
import Foundation
import ImageIO
import MediaIO
import Testing
import UniformTypeIdentifiers

@testable import RenderEngine

/// Preview sources are developed off the main actor (so the canvas' first draw is cheap), cached
/// for a few photos and can be prefetched.
struct RenderServiceTests {
    /// A PNG smaller than the preview size: ImageIO decodes it lazily, like a RAW file.
    private func makePNG(in directory: URL, name: String, value: CGFloat = 0.5) throws -> URL {
        let url = directory.appendingPathComponent(name)
        let color = try #require(
            CIColor(red: value, green: 0.3, blue: 0.2, alpha: 1, colorSpace: RenderContext.workingColorSpace))
        let ci = CIImage(color: color).cropped(to: CGRect(x: 0, y: 0, width: 64, height: 32))
        let image = try #require(RenderContext.shared.ciContext.createCGImage(ci, from: ci.extent))
        let destination = try #require(
            CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(destination, image, nil)
        #expect(CGImageDestinationFinalize(destination))
        return url
    }

    private func temporaryDirectory() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(
            "RenderServiceTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    @Test func previewIsDevelopedIntoMemory() async throws {
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = try makePNG(in: directory, name: "a.png")
        let lazy = try ImageSourceLoader.decode(url: url, maxPixelSize: 3072)
        #expect(lazy.image.cgImage == nil, "precondition: decoded lazily")

        let source = try await RenderService().previewSource(for: url, maxPixelSize: 3072)
        #expect(source.image.cgImage != nil)
        #expect(source.image.extent == lazy.image.extent)
        #expect(source.originalPixelSize == lazy.originalPixelSize)
    }

    @Test func prefetchedPhotoOpensFromTheCache() async throws {
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = try makePNG(in: directory, name: "b.png")
        let service = RenderService()
        await service.prefetch(url, maxPixelSize: 3072)
        #expect(await service.isCached(url, maxPixelSize: 3072))
        let first = try await service.previewSource(for: url, maxPixelSize: 3072)
        let second = try await service.previewSource(for: url, maxPixelSize: 3072)
        #expect(first.image === second.image)  // same object: the canvas and caches keep their work
    }

    @Test func cacheKeepsTheMostRecentPhotos() async throws {
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let urls = try (0..<3).map { try makePNG(in: directory, name: "\($0).png") }
        let service = RenderService(capacity: 2)
        for url in urls { _ = try await service.previewSource(for: url, maxPixelSize: 3072) }
        #expect(await !service.isCached(urls[0], maxPixelSize: 3072))
        #expect(await service.isCached(urls[1], maxPixelSize: 3072))
        #expect(await service.isCached(urls[2], maxPixelSize: 3072))
    }

    @Test func openWhilePrefetchingSharesTheDecode() async throws {
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = try makePNG(in: directory, name: "c.png")
        let service = RenderService()
        async let prefetch: Void = service.prefetch(url, maxPixelSize: 3072)
        let opened = try await service.previewSource(for: url, maxPixelSize: 3072)
        await prefetch
        let again = try await service.previewSource(for: url, maxPixelSize: 3072)
        #expect(opened.image === again.image)
    }
}

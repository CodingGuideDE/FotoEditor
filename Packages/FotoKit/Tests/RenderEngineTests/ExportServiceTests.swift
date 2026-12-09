import CoreImage
import EditModel
import Foundation
import ImageIO
import MediaIO
import Testing
import UniformTypeIdentifiers

@testable import RenderEngine

struct ExportServiceTests {
    private func temporaryDirectory() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(
            "ExportServiceTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    /// 16-bit PNG gradient (stored 80×40, EXIF orientation 6 → displayed 40×80) with GPS metadata.
    private func makeSource(in directory: URL, type: UTType = .png, bits: Int = 16) throws -> URL {
        let url = directory.appendingPathComponent("Source").appendingPathExtension(for: type)
        let space = try #require(CGColorSpace(name: CGColorSpace.displayP3))
        let info = CGImageAlphaInfo.noneSkipLast.rawValue | (bits == 16 ? CGBitmapInfo.byteOrder16Little.rawValue : 0)
        let context = try #require(
            CGContext(
                data: nil, width: 80, height: 40, bitsPerComponent: bits, bytesPerRow: 0, space: space, bitmapInfo: info
            ))
        let colors = [
            CGColor(red: 0.1, green: 0.2, blue: 0.4, alpha: 1), CGColor(red: 0.9, green: 0.6, blue: 0.3, alpha: 1),
        ]
        let gradient = try #require(CGGradient(colorsSpace: space, colors: colors as CFArray, locations: [0, 1]))
        context.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: 80, y: 0), options: [])
        let image = try #require(context.makeImage())
        let destination = try #require(
            CGImageDestinationCreateWithURL(url as CFURL, type.identifier as CFString, 1, nil))
        let properties: [CFString: Any] = [
            kCGImagePropertyOrientation: 6,
            kCGImagePropertyGPSDictionary: [kCGImagePropertyGPSLatitude: 48.1, kCGImagePropertyGPSLatitudeRef: "N"],
        ]
        CGImageDestinationAddImage(destination, image, properties as CFDictionary)
        #expect(CGImageDestinationFinalize(destination))
        return url
    }

    /// Decodes a file to linear Display P3 floats (one common space for comparisons).
    private func pixels(of url: URL) throws -> [Float] {
        let image = try #require(CIImage(contentsOf: url, options: [.applyOrientationProperty: true]))
        let width = Int(image.extent.width), height = Int(image.extent.height)
        var values = [Float](repeating: 0, count: width * height * 4)
        let space = try #require(CGColorSpace(name: CGColorSpace.extendedLinearDisplayP3))
        CIContext().render(
            image, toBitmap: &values, rowBytes: width * 16, bounds: image.extent, format: .RGBAf, colorSpace: space)
        return values
    }

    private func props(of url: URL) throws -> [CFString: Any] {
        let source = try #require(CGImageSourceCreateWithURL(url as CFURL, nil))
        return try #require(CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any])
    }

    @Test func exportsAllFormatsWithSameResolutionColorAndEdits() async throws {
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let sourceURL = try makeSource(in: directory)
        let originalData = try Data(contentsOf: sourceURL)

        var recipe = EditRecipe()
        recipe[.exposure] = 0.5
        let formats: [ExportFormat] = [.png, .tiff, .heic, .jpeg]
        let job = ExportService.Job(
            sourceURL: sourceURL, recipe: recipe, settings: ExportSettings(), formats: formats, directory: directory)
        let urls = try await ExportService().export(job)

        #expect(urls.map(\.lastPathComponent) == ["Source 2.png", "Source.tiff", "Source.heic", "Source.jpeg"])
        // The original is untouched.
        #expect(try Data(contentsOf: sourceURL) == originalData)

        for url in urls {
            let p = try props(of: url)
            #expect(p[kCGImagePropertyPixelWidth] as? Int == 40, "\(url.lastPathComponent)")
            #expect(p[kCGImagePropertyPixelHeight] as? Int == 80, "\(url.lastPathComponent)")
            #expect((p[kCGImagePropertyOrientation] as? Int ?? 1) == 1)
            #expect(p[kCGImagePropertyProfileName] as? String == "Display P3", "\(url.lastPathComponent)")
            #expect(p[kCGImagePropertyGPSDictionary] != nil, "\(url.lastPathComponent) keeps GPS by default")
        }
        // "Match source" keeps the 16-bit source at high bit depth wherever the format allows.
        #expect(try props(of: urls[0])[kCGImagePropertyDepth] as? Int == 16)
        #expect(try props(of: urls[1])[kCGImagePropertyDepth] as? Int == 16)
        #expect(try props(of: urls[2])[kCGImagePropertyDepth] as? Int == 10)
        #expect(try props(of: urls[3])[kCGImagePropertyDepth] as? Int == 8)

        // Same look in every format: lossless formats are identical, lossy ones within codec tolerance.
        let reference = try pixels(of: urls[0])
        let tolerances: [Float] = [0, 0.0005, 0.02, 0.02]
        for (url, tolerance) in zip(urls, tolerances) {
            let other = try pixels(of: url)
            #expect(other.count == reference.count)
            let meanError = zip(reference, other).map { abs($0 - $1) }.reduce(0, +) / Float(max(reference.count, 1))
            #expect(meanError <= max(tolerance, 0.0001), "\(url.lastPathComponent): mean error \(meanError)")
        }

        // The edit is applied: +0.5 EV (×1.41 linear) brightens the dark end; the bright end may clip.
        let original = try pixels(of: sourceURL)
        let darkest = original.indices.filter { $0 % 4 == 0 }.min { original[$0] < original[$1] } ?? 0
        let ratio = reference[darkest] / max(original[darkest], 1e-6)
        #expect(abs(ratio - 1.414) < 0.05, "dark pixel brightened by \(ratio)")
    }

    @Test func respectsSizeAndMetadataSettings() async throws {
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let sourceURL = try makeSource(in: directory)
        var settings = ExportSettings()
        settings.size = .longEdge(40)
        settings.metadata = .withoutLocation
        settings.colorSpace = .sRGB
        settings.bitDepth = .eight
        let job = ExportService.Job(
            sourceURL: sourceURL, recipe: EditRecipe(), settings: settings, formats: [.png], directory: directory,
            baseName: "Small")
        let url = try #require(try await ExportService().export(job).first)
        let p = try props(of: url)
        #expect(url.lastPathComponent == "Small.png")
        #expect(p[kCGImagePropertyPixelWidth] as? Int == 20)
        #expect(p[kCGImagePropertyPixelHeight] as? Int == 40)
        #expect(p[kCGImagePropertyDepth] as? Int == 8)
        #expect(p[kCGImagePropertyProfileName] as? String == "sRGB IEC61966-2.1")
        #expect(p[kCGImagePropertyGPSDictionary] == nil)
    }

    /// Sharpening, noise reduction and vignette render at full resolution (render scale 1) before
    /// the export is scaled down; the size must come out right and nothing may fail.
    @Test func exportsDetailAndVignetteAtSmallerSize() async throws {
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let sourceURL = try makeSource(in: directory)  // displayed 40×80
        var recipe = EditRecipe()
        recipe[.sharpenAmount] = 150
        recipe[.sharpenMasking] = 30
        recipe[.noiseReductionLuminance] = 50
        recipe[.noiseReductionColor] = 50
        recipe[.vignetteAmount] = -60
        var settings = ExportSettings()
        settings.size = .longEdge(40)
        settings.bitDepth = .eight
        let job = ExportService.Job(
            sourceURL: sourceURL, recipe: recipe, settings: settings, formats: [.png, .jpeg], directory: directory,
            baseName: "Detail")
        let urls = try await ExportService().export(job)
        #expect(urls.count == 2)
        for url in urls {
            let p = try props(of: url)
            #expect(p[kCGImagePropertyPixelWidth] as? Int == 20)
            #expect(p[kCGImagePropertyPixelHeight] as? Int == 40)
        }
    }

    /// The output size comes from the cropped image; it must not be stretched back to the source size.
    @Test func exportsOnlyTheCroppedRegion() async throws {
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let sourceURL = try makeSource(in: directory)  // displayed 40×80
        var recipe = EditRecipe()
        recipe.geometry.crop = NormalizedRect(x: 0.25, y: 0.5, width: 0.5, height: 0.25)  // 20×20 px
        var settings = ExportSettings()
        settings.bitDepth = .eight
        let job = ExportService.Job(
            sourceURL: sourceURL, recipe: recipe, settings: settings, formats: [.png], directory: directory,
            baseName: "Cropped")
        let url = try #require(try await ExportService().export(job).first)
        let p = try props(of: url)
        #expect(p[kCGImagePropertyPixelWidth] as? Int == 20)
        #expect(p[kCGImagePropertyPixelHeight] as? Int == 20)
    }

    /// Export runs Vision itself. Subject and background together cover every pixel, whatever
    /// Vision finds in the synthetic image, so the whole export must come out brighter.
    @Test func exportsSubjectAndBackgroundMasks() async throws {
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let sourceURL = try makeSource(in: directory)
        var brighter = LocalAdjustments()
        brighter[.exposure] = 1
        var recipe = EditRecipe()
        recipe.masks = [
            LocalAdjustmentMask(
                name: "Subject", components: [MaskComponent(kind: .subject(SubjectMask(target: .subject)))],
                adjustments: brighter),
            LocalAdjustmentMask(
                name: "Background", components: [MaskComponent(kind: .subject(SubjectMask(target: .background)))],
                adjustments: brighter),
        ]
        var settings = ExportSettings()
        settings.bitDepth = .eight
        let service = ExportService()
        let plain = try #require(
            try await service.export(
                ExportService.Job(
                    sourceURL: sourceURL, recipe: EditRecipe(), settings: settings, formats: [.png],
                    directory: directory, baseName: "Plain")
            ).first)
        let masked = try #require(
            try await service.export(
                ExportService.Job(
                    sourceURL: sourceURL, recipe: recipe, settings: settings, formats: [.png], directory: directory,
                    baseName: "Masked")
            ).first)
        let before = try pixels(of: plain)
        let after = try pixels(of: masked)
        #expect(before.count == after.count)
        let sumBefore = before.enumerated().filter { $0.offset % 4 != 3 }.reduce(0) { $0 + $1.element }
        let sumAfter = after.enumerated().filter { $0.offset % 4 != 3 }.reduce(0) { $0 + $1.element }
        #expect(sumAfter > sumBefore * 1.5)
    }

    @Test func exportsStraightenedPhotoWithoutEmptyCorners() async throws {
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let sourceURL = try makeSource(in: directory)  // displayed 40×80
        var recipe = EditRecipe()
        recipe.geometry.straighten = 8
        recipe.geometry.crop = StraightenGeometry.fitted(.full, degrees: 8, imageSize: CGSize(width: 40, height: 80))
        var settings = ExportSettings()
        settings.bitDepth = .eight
        let job = ExportService.Job(
            sourceURL: sourceURL, recipe: recipe, settings: settings, formats: [.png], directory: directory,
            baseName: "Straightened")
        let url = try #require(try await ExportService().export(job).first)
        let p = try props(of: url)
        let width = try #require(p[kCGImagePropertyPixelWidth] as? Int)
        let height = try #require(p[kCGImagePropertyPixelHeight] as? Int)
        #expect(width < 40 && height < 80 && width > 20 && height > 40)
        let values = try pixels(of: url)
        let corners = [0, width - 1, (height - 1) * width, height * width - 1]
        for index in corners {
            let rgb = values[index * 4] + values[index * 4 + 1] + values[index * 4 + 2]
            #expect(rgb > 0.05, "corner pixel \(index) is empty")
        }
    }

    @Test func reportsProgress() async throws {
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let sourceURL = try makeSource(in: directory, type: .jpeg, bits: 8)
        let counter = ProgressCounter()
        let job = ExportService.Job(
            sourceURL: sourceURL, recipe: EditRecipe(), settings: ExportSettings(), formats: [.png, .jpeg],
            directory: directory)
        _ = try await ExportService().export(job) { counter.record($0) }
        #expect(counter.values == [1, 2])
    }
}

private final class ProgressCounter: @unchecked Sendable {
    private let lock = NSLock()
    private var storage: [Int] = []
    var values: [Int] { lock.withLock { storage } }
    func record(_ value: Int) { lock.withLock { storage.append(value) } }
}

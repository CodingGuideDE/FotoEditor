import CoreImage
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers

@testable import MediaIO

private func source(
    size: CGSize = CGSize(width: 4000, height: 3000), bits: Int? = 8, isRAW: Bool = false,
    colorSpace: CFString? = CGColorSpace.sRGB, hasAlpha: Bool = false
) -> ExportSourceInfo {
    ExportSourceInfo(
        pixelSize: size, bitsPerComponent: bits, isRAW: isRAW, colorSpace: colorSpace.flatMap(CGColorSpace.init(name:)),
        hasAlpha: hasAlpha)
}

private func temporaryDirectory() throws -> URL {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent("ExportTests-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    return url
}

private func properties(of url: URL) throws -> [CFString: Any] {
    let source = try #require(CGImageSourceCreateWithURL(url as CFURL, nil))
    return try #require(CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any])
}

/// Smooth color gradient – sensitive to banding and color shifts.
private func gradient(width: Int = 64, height: Int = 32) -> CIImage {
    CIFilter(
        name: "CILinearGradient",
        parameters: [
            "inputPoint0": CIVector(x: 0, y: 0), "inputPoint1": CIVector(x: CGFloat(width), y: 0),
            "inputColor0": CIColor(red: 0.05, green: 0.1, blue: 0.3),
            "inputColor1": CIColor(red: 0.95, green: 0.6, blue: 0.2),
        ])!.outputImage!.cropped(to: CGRect(x: 0, y: 0, width: width, height: height))
}

struct ExportFormatTests {
    @Test func essentialFormatsAreAvailable() {
        let ids = Set(ExportFormat.available.map(\.id))
        for format in [ExportFormat.jpeg, .heic, .png, .tiff] {
            #expect(ids.contains(format.id), "\(format.displayName) should be exportable")
        }
    }

    @Test func everyAvailableFormatReallyEncodes() throws {
        // Guards the encode probe: anything offered in the UI must actually work.
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        for format in ExportFormat.available {
            let options = ResolvedExportOptions(
                settings: ExportSettings(), format: format, source: source(size: CGSize(width: 64, height: 32)))
            let url = directory.appendingPathComponent("probe").appendingPathExtension(format.fileExtension)
            try ImageEncoder.write(gradient(), context: CIContext(), options: options, metadata: [:], to: url)
            #expect(FileManager.default.fileExists(atPath: url.path), "\(format.displayName)")
        }
    }
}

struct ResolvedExportOptionsTests {
    @Test func qualityIsClampedToEncoderMaximum() throws {
        for format in ExportFormat.available {
            let options = ResolvedExportOptions(settings: ExportSettings(), format: format, source: source())
            #expect(options.quality <= format.maximumQuality)
        }
        let avif = try #require(ExportFormat.known.first { $0.displayName == "AVIF" })
        #expect(ResolvedExportOptions(settings: ExportSettings(), format: avif, source: source()).quality == 1.0)
    }

    @Test func jpegIsAlwaysEightBit() {
        var settings = ExportSettings()
        settings.bitDepth = .high
        #expect(ResolvedExportOptions(settings: settings, format: .jpeg, source: source(bits: 16)).storedBitDepth == 8)
    }

    @Test func matchSourceKeepsHighBitDepth() {
        let settings = ExportSettings()
        #expect(ResolvedExportOptions(settings: settings, format: .png, source: source(bits: 8)).bitsPerComponent == 8)
        #expect(
            ResolvedExportOptions(settings: settings, format: .png, source: source(bits: 16)).bitsPerComponent == 16)
        #expect(
            ResolvedExportOptions(settings: settings, format: .tiff, source: source(isRAW: true)).bitsPerComponent == 16
        )
        #expect(ResolvedExportOptions(settings: settings, format: .heic, source: source(bits: 10)).storedBitDepth == 10)
    }

    @Test func colorSpaceMatchesSourceOrFallsBack() {
        let settings = ExportSettings()
        let adobe = ResolvedExportOptions(
            settings: settings, format: .jpeg, source: source(colorSpace: CGColorSpace.adobeRGB1998))
        #expect(adobe.colorSpaceName == "Adobe RGB (1998)")
        let raw = ResolvedExportOptions(settings: settings, format: .jpeg, source: source(isRAW: true, colorSpace: nil))
        #expect(raw.colorSpaceName == "Display P3")
        let gray = ResolvedExportOptions(
            settings: settings, format: .jpeg, source: source(colorSpace: CGColorSpace.genericGrayGamma2_2))
        #expect(gray.colorSpaceName == "sRGB")
        let linear = ResolvedExportOptions(
            settings: settings, format: .png, source: source(colorSpace: CGColorSpace.extendedLinearSRGB))
        #expect(linear.colorSpaceName == "sRGB")
    }

    @Test func explicitColorSpace() {
        var settings = ExportSettings()
        settings.colorSpace = .proPhotoRGB
        #expect(
            ResolvedExportOptions(settings: settings, format: .tiff, source: source()).colorSpaceName == "ProPhoto RGB")
    }

    @Test func sizes() {
        var settings = ExportSettings()
        #expect(
            ResolvedExportOptions(settings: settings, format: .jpeg, source: source()).pixelSize
                == CGSize(width: 4000, height: 3000))
        settings.size = .longEdge(2000)
        #expect(
            ResolvedExportOptions(settings: settings, format: .jpeg, source: source()).pixelSize
                == CGSize(width: 2000, height: 1500))
        settings.size = .longEdge(10_000)  // never upscale
        #expect(
            ResolvedExportOptions(settings: settings, format: .jpeg, source: source()).pixelSize
                == CGSize(width: 4000, height: 3000))
        settings.size = .percent(25)
        #expect(
            ResolvedExportOptions(settings: settings, format: .jpeg, source: source()).pixelSize
                == CGSize(width: 1000, height: 750))
    }

    @Test func alphaOnlyForLosslessFormats() {
        let settings = ExportSettings()
        #expect(ResolvedExportOptions(settings: settings, format: .png, source: source(hasAlpha: true)).hasAlpha)
        #expect(!ResolvedExportOptions(settings: settings, format: .jpeg, source: source(hasAlpha: true)).hasAlpha)
        #expect(!ResolvedExportOptions(settings: settings, format: .png, source: source(hasAlpha: false)).hasAlpha)
    }
}

struct ImageEncoderTests {
    @Test(arguments: [(ExportFormat.png, 16), (.tiff, 16), (.heic, 10), (.jpeg, 8)])
    func writesBitDepthAndProfile(format: ExportFormat, expectedDepth: Int) throws {
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        var settings = ExportSettings()
        settings.bitDepth = .high
        settings.colorSpace = .displayP3
        let options = ResolvedExportOptions(
            settings: settings, format: format, source: source(size: CGSize(width: 64, height: 32)))
        let url = directory.appendingPathComponent("out").appendingPathExtension(format.fileExtension)
        try ImageEncoder.write(gradient(), context: CIContext(), options: options, metadata: [:], to: url)

        let props = try properties(of: url)
        #expect(props[kCGImagePropertyDepth] as? Int == expectedDepth)
        #expect(props[kCGImagePropertyProfileName] as? String == "Display P3")
        #expect(props[kCGImagePropertyPixelWidth] as? Int == 64)
        #expect(props[kCGImagePropertyPixelHeight] as? Int == 32)
        #expect((props[kCGImagePropertyHasAlpha] as? Bool ?? false) == false)
    }

    @Test func tiffIsCompressedLosslessly() throws {
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let options = ResolvedExportOptions(
            settings: ExportSettings(), format: .tiff, source: source(size: CGSize(width: 64, height: 32)))
        let url = directory.appendingPathComponent("out.tiff")
        try ImageEncoder.write(gradient(), context: CIContext(), options: options, metadata: [:], to: url)
        let tiff = try #require(try properties(of: url)[kCGImagePropertyTIFFDictionary] as? [CFString: Any])
        #expect(tiff[kCGImagePropertyTIFFCompression] as? Int == 5)
    }

    @Test func lowerQualityGivesSmallerJPEG() throws {
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        func size(quality: Double) throws -> Int {
            var settings = ExportSettings()
            settings.quality = quality
            let options = ResolvedExportOptions(
                settings: settings, format: .jpeg, source: source(size: CGSize(width: 512, height: 256)))
            let url = directory.appendingPathComponent("q\(quality).jpg")
            let noisy = CIFilter(name: "CIRandomGenerator")!.outputImage!.cropped(
                to: CGRect(x: 0, y: 0, width: 512, height: 256))
            try ImageEncoder.write(noisy, context: CIContext(), options: options, metadata: [:], to: url)
            return try #require(try FileManager.default.attributesOfItem(atPath: url.path)[.size] as? Int)
        }
        #expect(try size(quality: 0.3) < size(quality: 1.0))
    }

    @Test func neverOverwritesExistingFile() throws {
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("existing.png")
        try Data("keep me".utf8).write(to: url)
        let options = ResolvedExportOptions(
            settings: ExportSettings(), format: .png, source: source(size: CGSize(width: 64, height: 32)))
        #expect(throws: ExportError.cannotWrite(fileName: "existing.png")) {
            try ImageEncoder.write(gradient(), context: CIContext(), options: options, metadata: [:], to: url)
        }
        #expect(try Data(contentsOf: url) == Data("keep me".utf8))
    }
}

struct ExportMetadataTests {
    private let original: [CFString: Any] = [
        kCGImagePropertyOrientation: 6,
        kCGImagePropertyTIFFDictionary: [kCGImagePropertyTIFFMake: "Canon", kCGImagePropertyTIFFOrientation: 6],
        kCGImagePropertyExifDictionary: [
            kCGImagePropertyExifISOSpeedRatings: [200], kCGImagePropertyExifPixelXDimension: 6000,
        ],
        kCGImagePropertyGPSDictionary: [kCGImagePropertyGPSLatitude: 48.1],
        kCGImagePropertyIPTCDictionary: [kCGImagePropertyIPTCCity: "München", kCGImagePropertyIPTCKeywords: ["Alpen"]],
        kCGImagePropertyMakerAppleDictionary: ["1": 2],
    ]

    @Test func allKeepsLocationAndResetsOrientation() throws {
        let result = ExportMetadata.filtered(original, policy: .all)
        #expect(result[kCGImagePropertyOrientation] as? Int == 1)
        let tiff = try #require(result[kCGImagePropertyTIFFDictionary] as? [CFString: Any])
        #expect(tiff[kCGImagePropertyTIFFOrientation] as? Int == 1)
        #expect(tiff[kCGImagePropertyTIFFMake] as? String == "Canon")
        #expect(tiff[kCGImagePropertyTIFFSoftware] as? String == ExportMetadata.softwareName)
        #expect(result[kCGImagePropertyGPSDictionary] != nil)
        let exif = try #require(result[kCGImagePropertyExifDictionary] as? [CFString: Any])
        #expect(exif[kCGImagePropertyExifPixelXDimension] == nil)
        #expect(result[kCGImagePropertyMakerAppleDictionary] == nil)
    }

    @Test func withoutLocationRemovesGPSAndIPTCLocation() throws {
        let result = ExportMetadata.filtered(original, policy: .withoutLocation)
        #expect(result[kCGImagePropertyGPSDictionary] == nil)
        let iptc = try #require(result[kCGImagePropertyIPTCDictionary] as? [CFString: Any])
        #expect(iptc[kCGImagePropertyIPTCCity] == nil)
        #expect(iptc[kCGImagePropertyIPTCKeywords] != nil)
    }

    @Test func noneKeepsOnlyOrientation() {
        let result = ExportMetadata.filtered(original, policy: .none)
        #expect(result.count == 1)
        #expect(result[kCGImagePropertyOrientation] as? Int == 1)
    }
}

struct ExportNamingTests {
    @Test func appendsCounterLikeFinder() throws {
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let first = ExportNaming.destinationURL(in: directory, baseName: "IMG_1", format: .jpeg)
        #expect(first.lastPathComponent == "IMG_1.jpeg")
        try Data().write(to: first)
        #expect(
            ExportNaming.destinationURL(in: directory, baseName: "IMG_1", format: .jpeg).lastPathComponent
                == "IMG_1 2.jpeg")
        // Different format → no clash.
        #expect(
            ExportNaming.destinationURL(in: directory, baseName: "IMG_1", format: .png).lastPathComponent == "IMG_1.png"
        )
    }
}

struct SettingsCodingTests {
    @Test func roundTrip() throws {
        var settings = ExportSettings()
        settings.size = .longEdge(2048)
        settings.metadata = .withoutLocation
        let decoded = try JSONDecoder().decode(ExportSettings.self, from: JSONEncoder().encode(settings))
        #expect(decoded == settings)
    }
}

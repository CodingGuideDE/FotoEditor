import CoreGraphics
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers

@testable import MediaIO

struct ImageMetadataTests {
    private let factory: TestImageFactory

    init() throws {
        factory = try TestImageFactory()
    }

    @Test func readsCameraLensAndCaptureDate() throws {
        let properties: [CFString: Any] = [
            kCGImagePropertyOrientation: 6,
            kCGImagePropertyTIFFDictionary: [
                kCGImagePropertyTIFFMake: "Canon",
                kCGImagePropertyTIFFModel: "Canon EOS R5",
            ],
            kCGImagePropertyExifDictionary: [
                kCGImagePropertyExifLensModel: "RF24-70mm F2.8 L IS USM",
                kCGImagePropertyExifDateTimeOriginal: "2026:07:14 18:30:05",
                kCGImagePropertyExifOffsetTimeOriginal: "+02:00",
                kCGImagePropertyExifFNumber: 2.8,
                kCGImagePropertyExifExposureTime: 0.004,
                kCGImagePropertyExifISOSpeedRatings: [200],
                kCGImagePropertyExifFocalLength: 35,
            ],
        ]
        let url = try factory.write([factory.makeCGImage(width: 40, height: 20)], type: .jpeg, properties: properties)

        let metadata = try ImageMetadata.read(from: url)
        #expect(metadata.contentType == .jpeg)
        #expect(!metadata.isRAW)
        #expect(metadata.orientation == 6)
        #expect(metadata.pixelSize == CGSize(width: 20, height: 40))
        #expect(metadata.bitsPerComponent == 8)
        #expect(metadata.cameraName == "Canon EOS R5")
        #expect(metadata.lensModel == "RF24-70mm F2.8 L IS USM")
        #expect(metadata.fNumber == 2.8)
        #expect(metadata.exposureTime == 0.004)
        #expect(metadata.iso == 200)
        #expect(metadata.focalLength == 35)

        // 18:30:05 at +02:00 = 16:30:05 UTC
        let expected = try #require(
            DateComponents(
                calendar: Calendar(identifier: .gregorian), timeZone: TimeZone(identifier: "UTC"),
                year: 2026, month: 7, day: 14, hour: 16, minute: 30, second: 5
            ).date)
        #expect(metadata.captureDate == expected)
    }

    @Test func detectsAlpha() throws {
        let opaque = try factory.write([factory.makeCGImage(width: 4, height: 4)], type: .png)
        let transparent = try factory.write([factory.makeCGImage(width: 4, height: 4, alpha: true)], type: .png)
        #expect(try !ImageMetadata.read(from: opaque).hasAlpha)
        #expect(try ImageMetadata.read(from: transparent).hasAlpha)
    }

    @Test func missingMetadataIsNil() throws {
        let url = try factory.writeImage(type: .png)
        let metadata = try ImageMetadata.read(from: url)
        #expect(metadata.cameraName == nil)
        #expect(metadata.captureDate == nil)
        #expect(metadata.fNumber == nil && metadata.exposureTime == nil && metadata.iso == nil)
        #expect(metadata.colorProfileName != nil)  // sRGB is embedded by the factory
    }

    @Test(arguments: [
        ("Canon", "Canon EOS R5", "Canon EOS R5"),
        ("NIKON CORPORATION", "NIKON Z 8", "NIKON CORPORATION NIKON Z 8"),
        ("FUJIFILM", "X-T5", "FUJIFILM X-T5"),
    ])
    func cameraNameAvoidsDuplicateMake(make: String, model: String, expected: String) throws {
        let properties: [CFString: Any] = [
            kCGImagePropertyTIFFDictionary: [kCGImagePropertyTIFFMake: make, kCGImagePropertyTIFFModel: model]
        ]
        let url = try factory.write([factory.makeCGImage(width: 4, height: 4)], type: .jpeg, properties: properties)
        #expect(try ImageMetadata.read(from: url).cameraName == expected)
    }

    @Test func exifDateWithoutOffsetUsesLocalTimeZone() throws {
        let date = try #require(ImageProperties.exifDate("2026:01:02 03:04:05", offset: nil))
        let components = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)
        #expect(components == DateComponents(year: 2026, month: 1, day: 2, hour: 3, minute: 4, second: 5))
        #expect(ImageProperties.exifDate("garbage", offset: nil) == nil)
        #expect(ImageProperties.exifDate("2026:01:02 03:04:05", offset: "-05:30") != nil)
    }
}

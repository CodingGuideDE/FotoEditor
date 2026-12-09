import CoreGraphics
import CoreImage
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers

@testable import MediaIO

struct ImageSourceLoaderTests {
    private let factory: TestImageFactory

    init() throws {
        factory = try TestImageFactory()
    }

    /// P0 and P1 formats from PRODUCT_SPEC.md §11 that ImageIO can also write (so we can
    /// create test files). WebP, JPEG XL and plain HEIF are read-only in ImageIO and need real fixtures.
    @Test(arguments: [
        UTType.jpeg, .png, .tiff, .heic, .gif, .bmp, UTType("public.avif"), UTType("public.jpeg-2000"),
        UTType("com.adobe.photoshop-image"), UTType("com.ilm.openexr-image"),
    ])
    func decodesFormat(type: UTType?) throws {
        let type = try #require(type)
        try #require(TestImageFactory.canWrite(type), "ImageIO cannot write \(type.identifier) on this system")
        let url = try factory.writeImage(type: type)

        let decoded = try ImageSourceLoader.decode(url: url)
        #expect(!decoded.isRAW)
        #expect(decoded.contentType.conforms(to: type))
        #expect(decoded.originalPixelSize == CGSize(width: 40, height: 20))
        #expect(decoded.image.extent.size == CGSize(width: 40, height: 20))
    }

    @Test(arguments: [UTType.png, .tiff])
    func decodesSixteenBit(type: UTType) throws {
        let image = try factory.makeCGImage(width: 40, height: 20, bitsPerComponent: 16)
        let url = try factory.write([image], type: type)
        #expect(try ImageMetadata.read(from: url).bitsPerComponent == 16)
        let decoded = try ImageSourceLoader.decode(url: url)
        #expect(decoded.image.extent.size == CGSize(width: 40, height: 20))
    }

    @Test func appliesExifOrientation() throws {
        // Orientation 6 = rotated 90° CW: stored 40×20, displayed 20×40.
        let url = try factory.writeImage(type: .jpeg, orientation: 6)
        let full = try ImageSourceLoader.decode(url: url)
        #expect(full.originalPixelSize == CGSize(width: 20, height: 40))
        #expect(full.image.extent.size == CGSize(width: 20, height: 40))

        let preview = try ImageSourceLoader.decode(url: url, maxPixelSize: 10)
        #expect(preview.originalPixelSize == CGSize(width: 20, height: 40))
        #expect(preview.image.extent.height > preview.image.extent.width)
        #expect(max(preview.image.extent.width, preview.image.extent.height) <= 10)
    }

    @Test func decodesPrimaryImageOfMultiImageHEIC() throws {
        let small = try factory.makeCGImage(width: 10, height: 10)
        let large = try factory.makeCGImage(width: 40, height: 20)
        let url = try factory.write([small, large], type: .heic, primaryIndex: 1)

        let decoded = try ImageSourceLoader.decode(url: url)
        #expect(decoded.image.extent.size == CGSize(width: 40, height: 20))
        #expect(decoded.originalPixelSize == CGSize(width: 40, height: 20))
    }

    @Test func recognizesFileWithWrongExtension() throws {
        // A PNG saved as ".jpg" – common after renaming or from web downloads.
        let url = try factory.writeImage(type: .png, fileName: "mislabeled.jpg")
        let decoded = try ImageSourceLoader.decode(url: url)
        #expect(decoded.contentType == .png)
        #expect(decoded.image.extent.size == CGSize(width: 40, height: 20))
    }

    @Test func recognizesFileWithoutExtension() throws {
        let url = try factory.writeImage(type: .heic, fileName: "IMG_0001")
        #expect(SupportedFormats.canImport(url))
        let decoded = try ImageSourceLoader.decode(url: url)
        #expect(decoded.contentType == .heic)
    }

    @Test func embeddedPreviewIsOrientedAndBounded() throws {
        let url = try factory.writeImage(width: 400, height: 200, type: .jpeg, orientation: 6)
        let preview = try ImageSourceLoader.embeddedPreview(url: url, maxPixelSize: 100)
        #expect(preview.originalPixelSize == CGSize(width: 200, height: 400))
        #expect(preview.image.extent.height > preview.image.extent.width)
        #expect(max(preview.image.extent.width, preview.image.extent.height) <= 100)
    }

    @Test func thumbnailIsOrientedAndBounded() throws {
        let url = try factory.writeImage(width: 400, height: 200, type: .jpeg, orientation: 6)
        let thumbnail = try ImageSourceLoader.thumbnail(url: url, maxPixelSize: 100)
        #expect(thumbnail.height > thumbnail.width)
        #expect(max(thumbnail.width, thumbnail.height) <= 100)
    }

    @Test func thumbnailRejectsNonImages() throws {
        let url = try factory.writeFile("notes.txt")
        #expect(throws: ImageLoadingError.unsupportedFormat("notes.txt")) {
            try ImageSourceLoader.thumbnail(url: url, maxPixelSize: 100)
        }
    }

    @Test func rejectsUnknownExtension() throws {
        let url = try factory.writeFile("notes.xyz123")
        #expect(throws: ImageLoadingError.unsupportedFormat("notes.xyz123")) {
            try ImageSourceLoader.decode(url: url)
        }
    }

    @Test func reportsDamagedImageAsUnreadable() throws {
        let url = try factory.writeFile("broken.jpg", contents: "definitely not JPEG data")
        #expect(throws: ImageLoadingError.unreadable("broken.jpg")) {
            try ImageSourceLoader.decode(url: url)
        }
    }

    @Test func unsupportedCameraMessageNamesTheCamera() {
        let error = ImageLoadingError.unsupportedCamera(fileName: "IMG_1.CR3", camera: "Canon EOS R1")
        let message = error.errorDescription ?? ""
        #expect(message.contains("IMG_1.CR3"))
        #expect(message.contains("Canon EOS R1"))
    }
}

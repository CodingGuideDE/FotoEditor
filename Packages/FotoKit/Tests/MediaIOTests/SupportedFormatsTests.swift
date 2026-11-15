import Foundation
import Testing
import UniformTypeIdentifiers

@testable import MediaIO

struct SupportedFormatsTests {
    @Test func coversEssentialFormats() {
        let imports = SupportedFormats.importTypes
        for essential in [UTType.jpeg, .png, .heic, .tiff, .rawImage] {
            #expect(imports.contains(essential), "missing import type \(essential.identifier)")
        }
        let exports = SupportedFormats.exportTypes
        for essential in [UTType.jpeg, .png, .heic, .tiff] {
            #expect(exports.contains(essential), "missing export type \(essential.identifier)")
        }
    }

    @Test func importTypesAreStillImages() {
        #expect(SupportedFormats.importTypes.allSatisfy { $0.conforms(to: .image) })
    }

    /// RAW and DNG extensions are recognized without reading the file (P0, PRODUCT_SPEC.md §11).
    @Test(arguments: ["CR2", "cr3", "NEF", "arw", "RAF", "orf", "rw2", "pef", "srw", "dng"])
    func recognizesRAWExtensions(fileExtension: String) throws {
        let type = try #require(UTType(filenameExtension: fileExtension))
        #expect(SupportedFormats.isRAW(type))
        #expect(SupportedFormats.canImport(type))
    }

    @Test func rejectsNonImageTypes() {
        for type in [UTType.plainText, .pdf, .mpeg4Movie, .xml] {
            #expect(!SupportedFormats.canImport(type), "\(type.identifier) must not be importable")
        }
    }

    @Test func contentTypeOfMissingFileIsNil() {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).jpg")
        #expect(SupportedFormats.contentType(of: url) == nil)
        #expect(!SupportedFormats.canImport(url))
    }
}

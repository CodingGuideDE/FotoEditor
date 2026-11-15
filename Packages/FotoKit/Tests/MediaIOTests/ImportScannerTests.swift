import Foundation
import Testing
import UniformTypeIdentifiers

@testable import MediaIO

struct ImportScannerTests {
    private let factory: TestImageFactory

    init() throws {
        factory = try TestImageFactory()
    }

    private func names(_ urls: [URL]) -> [String] {
        urls.map(\.lastPathComponent)
    }

    /// Sorted by full path with Finder's number-aware comparison ("IMG_2" before "IMG_10").
    @Test func findsImagesRecursivelyInPathOrder() throws {
        try factory.writeImage(type: .jpeg, fileName: "IMG_10.jpg")
        try factory.writeImage(type: .jpeg, fileName: "IMG_2.jpg")
        try factory.writeImage(type: .png, fileName: "scan.png", subfolder: "Trip/Day 1")
        try factory.writeImage(type: .heic, fileName: "phone.HEIC", subfolder: "Trip")
        try factory.writeFile("readme.txt")
        try factory.writeFile("IMG_2.xmp", subfolder: "Trip")  // sidecar

        let result = try ImportScanner.scan([factory.directory])
        #expect(names(result.images) == ["IMG_2.jpg", "IMG_10.jpg", "scan.png", "phone.HEIC"])
        #expect(result.skipped.isEmpty)
    }

    @Test func skipsHiddenFilesAndPackageContents() throws {
        try factory.writeImage(type: .jpeg, fileName: "visible.jpg")
        try factory.writeImage(type: .jpeg, fileName: ".hidden.jpg")
        try factory.writeImage(type: .jpeg, fileName: "cached.jpg", subfolder: ".thumbnails")
        try factory.writeImage(type: .jpeg, fileName: "inside.jpg", subfolder: "Some.app/Contents/Resources")

        let result = try ImportScanner.scan([factory.directory])
        #expect(names(result.images) == ["visible.jpg"])
    }

    @Test func reportsExplicitlySelectedUnsupportedFiles() throws {
        let image = try factory.writeImage(type: .tiff)
        let text = try factory.writeFile("notes.txt")
        let missing = factory.directory.appendingPathComponent("gone.jpg")

        let result = try ImportScanner.scan([image, text, missing])
        #expect(result.images == [image])
        #expect(result.skipped == [text, missing])
    }

    @Test func acceptsExplicitFileWithoutExtension() throws {
        let url = try factory.writeImage(type: .jpeg, fileName: "photo")
        let result = try ImportScanner.scan([url])
        #expect(result.images == [url])
    }

    @Test func deduplicatesOverlappingSelection() throws {
        let file = try factory.writeImage(type: .jpeg, fileName: "a.jpg", subfolder: "Album")
        let folder = factory.directory.appendingPathComponent("Album", isDirectory: true)

        let result = try ImportScanner.scan([file, folder, factory.directory])
        #expect(names(result.images) == ["a.jpg"])
    }

    @Test func emptyFolderYieldsNothing() throws {
        let result = try ImportScanner.scan([factory.directory])
        #expect(result == ImportScanResult())
    }

    @Test func honorsCancellation() async throws {
        try factory.writeImage(type: .jpeg)
        let directory = factory.directory
        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try ImportScanner.scan([directory])
        }
        await #expect(throws: CancellationError.self) {
            try await task.value
        }
    }
}

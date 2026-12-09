import EditModel
import Foundation
import Testing

@testable import Library

@MainActor
struct PhotoLibraryTests {
    private let files: TestFiles
    private let bookmarks = MockBookmarks()
    private let library: PhotoLibrary

    init() throws {
        files = try TestFiles()
        library = try PhotoLibrary.inMemory(bookmarks: bookmarks)
    }

    @Test func startsEmpty() {
        #expect(library.assets.isEmpty)
        #expect(!library.isImporting)
    }

    @Test func importsFilesAndFoldersWithoutDuplicates() async throws {
        let single = try files.jpeg("single.jpg")
        try files.jpeg("a.jpg", subfolder: "Trip")
        try files.jpeg("b.jpg", subfolder: "Trip/Day 2")
        let folder = files.directory.appendingPathComponent("Trip", isDirectory: true)

        let first = try await library.importPhotos([single, folder])
        #expect(first.added.count == 3)
        #expect(first.skipped.isEmpty)
        #expect(Set(library.assets.map(\.fileName)) == ["single.jpg", "a.jpg", "b.jpg"])

        // Re-importing the same selection adds nothing.
        let second = try await library.importPhotos([folder, single])
        #expect(second.added.isEmpty)
        #expect(library.assets.count == 3)
    }

    @Test func newestImportComesFirst() async throws {
        let old = try files.jpeg("old.jpg")
        let new = try files.jpeg("new.jpg")
        try await library.importPhotos([old])
        try await Task.sleep(for: .milliseconds(10))
        try await library.importPhotos([new])
        #expect(library.assets.map(\.fileName) == ["new.jpg", "old.jpg"])
    }

    @Test func reportsSkippedFiles() async throws {
        let image = try files.jpeg("ok.jpg")
        let text = try files.text("notes.txt")
        let summary = try await library.importPhotos([image, text])
        #expect(summary.added.map(\.fileName) == ["ok.jpg"])
        #expect(summary.skipped == [text])
    }

    @Test func storesFileInfo() async throws {
        let url = try files.jpeg("info.jpg")
        let asset = try #require(try await library.importPhotos([url]).added.first)
        #expect(asset.isRAW == false)
        #expect(asset.originalPath == url.standardizedFileURL.resolvingSymlinksInPath().path)
        #expect(asset.bookmarkData == Data(url.path.utf8))
    }

    @Test func resolvesBookmarkToOriginal() async throws {
        let url = try files.jpeg("open.jpg")
        let asset = try #require(try await library.importPhotos([url]).added.first)
        #expect(try library.resolveURL(of: asset).path == url.path)
    }

    @Test func missingOriginalThrowsFileMissing() async throws {
        let url = try files.jpeg("gone.jpg")
        let asset = try #require(try await library.importPhotos([url]).added.first)
        try FileManager.default.removeItem(at: url)
        #expect(throws: LibraryError.fileMissing("gone.jpg")) {
            try library.resolveURL(of: asset)
        }
    }

    @Test func staleBookmarkIsRefreshed() async throws {
        let url = try files.jpeg("stale.jpg")
        let asset = try #require(try await library.importPhotos([url]).added.first)
        bookmarks.markStale(url)
        let resolved = try library.resolveURL(of: asset)
        #expect(resolved.path == url.path)
        #expect(asset.bookmarkData == Data(url.path.utf8))
        // Second resolution is no longer stale and still works.
        #expect(try library.resolveURL(of: asset).path == url.path)
    }

    @Test func importingForOpenReturnsExistingAsset() async throws {
        let url = try files.jpeg("finder.jpg")
        let first = try #require(try await library.asset(importing: url))
        let second = try #require(try await library.asset(importing: url))
        #expect(first.id == second.id)
        #expect(library.assets.count == 1)
    }

    // MARK: Removing

    @Test func removingKeepsOriginalFilesAndOtherPhotos() async throws {
        let keep = try files.jpeg("keep.jpg")
        let drop = try files.jpeg("drop.jpg")
        let originalData = try Data(contentsOf: drop)
        try await library.importPhotos([keep, drop])
        let asset = try #require(library.assets.first { $0.fileName == "drop.jpg" })
        try library.saveRecipe(editedRecipe(), for: asset)

        try library.remove([asset])

        #expect(library.assets.map(\.fileName) == ["keep.jpg"])
        // The original is untouched.
        #expect(try Data(contentsOf: drop) == originalData)
    }

    @Test func removedPhotoCanBeImportedAgainWithoutItsEdit() async throws {
        let url = try files.jpeg("again.jpg")
        let asset = try #require(try await library.importPhotos([url]).added.first)
        try library.saveRecipe(editedRecipe(), for: asset)
        try library.remove([asset])

        let summary = try await library.importPhotos([url])
        let reimported = try #require(summary.added.first)
        #expect(library.assets.count == 1)
        #expect(!reimported.isEdited)
        #expect(try library.recipe(for: reimported).isNeutral)
    }

    @Test func removingSeveralPhotosAtOnce() async throws {
        try files.jpeg("1.jpg", subfolder: "Set")
        try files.jpeg("2.jpg", subfolder: "Set")
        try files.jpeg("3.jpg", subfolder: "Set")
        try await library.importPhotos([files.directory.appendingPathComponent("Set", isDirectory: true)])
        let toRemove = library.assets.filter { $0.fileName != "2.jpg" }
        try library.remove(toRemove)
        #expect(library.assets.map(\.fileName) == ["2.jpg"])

        try library.remove([])  // no-op
        #expect(library.assets.count == 1)
    }

    // MARK: Availability

    @Test func photosOnADisconnectedDriveAreHiddenUntilItIsBack() async throws {
        let stays = try files.jpeg("stays.jpg")
        let external = try files.jpeg("external.jpg", subfolder: "Drive")
        try await library.importPhotos([stays, external])
        let asset = try #require(library.assets.first { $0.fileName == "external.jpg" })
        try library.saveRecipe(editedRecipe(), for: asset)
        await library.refreshAvailability()
        #expect(Set(library.availableAssets.map(\.fileName)) == ["stays.jpg", "external.jpg"])

        // "Disconnect the drive": its folder disappears.
        let drive = files.directory.appendingPathComponent("Drive", isDirectory: true)
        let parked = files.directory.appendingPathComponent("Parked", isDirectory: true)
        try FileManager.default.moveItem(at: drive, to: parked)
        await library.refreshAvailability()
        #expect(library.availableAssets.map(\.fileName) == ["stays.jpg"])
        // Still in the catalog, edit included.
        #expect(library.assets.count == 2)
        #expect(asset.isEdited)

        // "Reconnect": it is shown again, with its edit.
        try FileManager.default.moveItem(at: parked, to: drive)
        await library.refreshAvailability()
        #expect(Set(library.availableAssets.map(\.fileName)) == ["stays.jpg", "external.jpg"])
        #expect(try library.recipe(for: asset) == editedRecipe())
    }

    @Test func hiddenPhotoIsNotImportedTwice() async throws {
        let url = try files.jpeg("once.jpg", subfolder: "Drive")
        try await library.importPhotos([url])
        let drive = files.directory.appendingPathComponent("Drive", isDirectory: true)
        let parked = files.directory.appendingPathComponent("Parked", isDirectory: true)
        try FileManager.default.moveItem(at: drive, to: parked)
        await library.refreshAvailability()
        #expect(library.availableAssets.isEmpty)

        try FileManager.default.moveItem(at: parked, to: drive)
        let summary = try await library.importPhotos([url])
        #expect(summary.added.isEmpty)
        #expect(library.assets.count == 1)
    }

    @Test func importedPhotosAreAvailableRightAway() async throws {
        await library.refreshAvailability()
        #expect(library.availableIDs == [])
        let url = try files.jpeg("new.jpg")
        try await library.importPhotos([url])
        // No new check needed: the photo was just reachable.
        #expect(library.availableAssets.map(\.fileName) == ["new.jpg"])
    }

    private func editedRecipe() -> EditRecipe {
        var recipe = EditRecipe()
        recipe[.exposure] = 1
        return recipe
    }

    @Test func importingUnsupportedFileForOpenReturnsNil() async throws {
        let text = try files.text("readme.txt")
        #expect(try await library.asset(importing: text) == nil)
        #expect(library.assets.isEmpty)
    }
}

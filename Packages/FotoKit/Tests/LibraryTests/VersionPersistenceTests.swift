import EditModel
import Foundation
import SwiftData
import Testing

@testable import Library

/// Edit versions in the catalog (ADR-009).
@MainActor
struct VersionPersistenceTests {
    private let files: TestFiles
    private let bookmarks = MockBookmarks()

    init() throws {
        files = try TestFiles()
    }

    private func recipe(exposure: Double) -> EditRecipe {
        var recipe = EditRecipe()
        recipe[.exposure] = exposure
        return recipe
    }

    @Test func aPhotoWithoutVersionsHasItsEditAsTheOnlyOne() async throws {
        let library = try PhotoLibrary.inMemory(bookmarks: bookmarks)
        let asset = try #require(try await library.importPhotos([try files.jpeg("one.jpg")]).added.first)
        try library.saveRecipe(recipe(exposure: 1), for: asset)
        let set = try library.versions(for: asset)
        #expect(set.versions.count == 1)
        #expect(set.active.recipe == recipe(exposure: 1))
        #expect(asset.versionCount == nil)
    }

    @Test func severalVersionsAreSavedAndTheActiveOneIsTheEdit() async throws {
        let library = try PhotoLibrary.inMemory(bookmarks: bookmarks)
        let asset = try #require(try await library.importPhotos([try files.jpeg("two.jpg")]).added.first)
        var set = EditVersionSet(recipe: recipe(exposure: 1))
        set.add(recipe(exposure: -1), name: "Dark")
        try library.saveVersions(set, for: asset)

        #expect(asset.versionCount == 2)
        #expect(try library.recipe(for: asset) == recipe(exposure: -1), "thumbnails show the active version")
        let loaded = try library.versions(for: asset)
        #expect(loaded == set)

        // Back to one version: the stored list goes away, the edit stays.
        let first = try #require(set.versions.first).id
        set.activate(first)
        set.remove(try #require(set.versions.last).id)
        try library.saveVersions(set, for: asset)
        #expect(asset.versionsData == nil)
        #expect(asset.versionCount == nil)
        #expect(try library.recipe(for: asset) == recipe(exposure: 1))
    }

    @Test func anUneditedActiveVersionKeepsTheOthers() async throws {
        let library = try PhotoLibrary.inMemory(bookmarks: bookmarks)
        let asset = try #require(try await library.importPhotos([try files.jpeg("three.jpg")]).added.first)
        var set = EditVersionSet(recipe: recipe(exposure: 1))
        set.add(EditRecipe())
        try library.saveVersions(set, for: asset)
        #expect(!asset.isEdited)
        #expect(try library.versions(for: asset).versions.count == 2)
    }
}

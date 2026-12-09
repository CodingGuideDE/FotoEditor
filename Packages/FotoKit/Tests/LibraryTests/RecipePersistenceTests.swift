import EditModel
import Foundation
import SwiftData
import Testing

@testable import Library

@MainActor
struct RecipePersistenceTests {
    private let files: TestFiles
    private let bookmarks = MockBookmarks()

    init() throws {
        files = try TestFiles()
    }

    private func editedRecipe() -> EditRecipe {
        var recipe = EditRecipe()
        recipe[.exposure] = 0.7
        recipe[.contrast] = 25
        recipe[.saturation] = -40
        return recipe
    }

    @Test func unEditedPhotoHasNeutralRecipe() async throws {
        let library = try PhotoLibrary.inMemory(bookmarks: bookmarks)
        let asset = try #require(try await library.importPhotos([try files.jpeg("plain.jpg")]).added.first)
        #expect(!asset.isEdited)
        #expect(try library.recipe(for: asset) == EditRecipe())
    }

    @Test func savedRecipeIsLoadedAgain() async throws {
        let library = try PhotoLibrary.inMemory(bookmarks: bookmarks)
        let asset = try #require(try await library.importPhotos([try files.jpeg("edit.jpg")]).added.first)
        try library.saveRecipe(editedRecipe(), for: asset)
        #expect(asset.isEdited)
        #expect(try library.recipe(for: asset) == editedRecipe())
    }

    @Test func savingNeutralRecipeRemovesTheEdit() async throws {
        let library = try PhotoLibrary.inMemory(bookmarks: bookmarks)
        let asset = try #require(try await library.importPhotos([try files.jpeg("reset.jpg")]).added.first)
        try library.saveRecipe(editedRecipe(), for: asset)
        try library.saveRecipe(EditRecipe(), for: asset)
        #expect(!asset.isEdited)
        #expect(asset.recipeData == nil)
    }

    @Test func recipeSurvivesReopeningTheCatalog() async throws {
        let store = files.directory.appendingPathComponent("Catalog.store")
        let id: UUID
        do {
            let container = try ModelContainer(
                for: PhotoAsset.self, configurations: ModelConfiguration(url: store))
            let library = PhotoLibrary(container: container, bookmarks: bookmarks)
            let asset = try #require(try await library.importPhotos([try files.jpeg("persist.jpg")]).added.first)
            try library.saveRecipe(editedRecipe(), for: asset)
            id = asset.id
        }
        let container = try ModelContainer(for: PhotoAsset.self, configurations: ModelConfiguration(url: store))
        let reopened = PhotoLibrary(container: container, bookmarks: bookmarks)
        let asset = try #require(reopened.assets.first { $0.id == id })
        #expect(try reopened.recipe(for: asset) == editedRecipe())
    }

    @Test func recipeFromNewerAppVersionIsNotSilentlyDropped() async throws {
        let library = try PhotoLibrary.inMemory(bookmarks: bookmarks)
        let asset = try #require(try await library.importPhotos([try files.jpeg("future.jpg")]).added.first)
        asset.recipeData = Data(#"{"schemaVersion": 999}"#.utf8)
        #expect(throws: RecipeCoder.Error.unsupportedSchemaVersion(999)) {
            try library.recipe(for: asset)
        }
    }
}

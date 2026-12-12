import Foundation
import SwiftData

/// One photo in the catalog. The original stays where it is; the catalog keeps a
/// security-scoped bookmark so the sandboxed app can reopen it after a relaunch.
@Model
public final class PhotoAsset {
    @Attribute(.unique) public var id: UUID
    /// Security-scoped bookmark to the original file (see `BookmarkCoding`).
    public var bookmarkData: Data
    /// Standardized path at import time. Used to skip duplicates on re-import.
    public var originalPath: String
    public var fileName: String
    public var importDate: Date
    /// `DateTimeOriginal` from EXIF, if present.
    public var captureDate: Date?
    public var isRAW: Bool
    /// The edit as JSON (`RecipeCoder`), `nil` while the photo is unedited. Optional so that
    /// SwiftData migrates existing catalogs automatically. Read and write it through
    /// `PhotoLibrary.recipe(for:)` and `PhotoLibrary.saveRecipe(_:for:)`.
    public internal(set) var recipeData: Data?
    /// All edit versions of the photo (`EditVersionCoder`), `nil` while it has only one. The
    /// active version's edit is `recipeData`. Read and write through `PhotoLibrary.versions(for:)`
    /// and `PhotoLibrary.saveVersions(_:for:)`. Optional so that SwiftData migrates existing
    /// catalogs automatically (ADR-009).
    public internal(set) var versionsData: Data?
    /// Number of versions when there are several (library badge), otherwise `nil`.
    public internal(set) var versionCount: Int?

    /// `true` when the photo has a non-neutral edit.
    public var isEdited: Bool { recipeData != nil }

    public init(
        id: UUID = UUID(), bookmarkData: Data, originalPath: String, fileName: String, importDate: Date,
        captureDate: Date?, isRAW: Bool
    ) {
        self.id = id
        self.bookmarkData = bookmarkData
        self.originalPath = originalPath
        self.fileName = fileName
        self.importDate = importDate
        self.captureDate = captureDate
        self.isRAW = isRAW
    }
}

import EditModel
import Foundation
import Observation
import SwiftData
import os

/// The photo catalog: imported photos, persisted with SwiftData.
///
/// Importing only records a photo (bookmark + file info); it never opens or modifies it.
@MainActor
@Observable
public final class PhotoLibrary {
    /// All photos, most recently imported first.
    public private(set) var assets: [PhotoAsset] = []
    public private(set) var isImporting = false
    /// IDs of the photos whose original can be reached right now; `nil` until the first check
    /// (`refreshAvailability()`) has finished.
    public private(set) var availableIDs: Set<UUID>?

    /// The photos the library shows: those whose original can be reached right now. Photos on a
    /// disconnected drive stay in the catalog (with their edits) and reappear once it is
    /// connected again and `refreshAvailability()` ran. Empty until the first check finished.
    // SPEC: PRODUCT_SPEC §10 – unavailable photos are hidden, not marked (user decision 2026-11-24).
    public var availableAssets: [PhotoAsset] {
        guard let availableIDs else { return [] }
        return assets.filter { availableIDs.contains($0.id) }
    }

    /// Retained on purpose: a `ModelContext` does not keep its container alive.
    @ObservationIgnored private let container: ModelContainer
    @ObservationIgnored private let context: ModelContext
    @ObservationIgnored private let bookmarks: any BookmarkCoding
    @ObservationIgnored private let logger = Logger(subsystem: "com.fotoeditor.app", category: "Library")
    /// The newest availability check. Checks run one after another, so the last one requested
    /// always writes last and every caller returns with an up-to-date result.
    @ObservationIgnored private var availabilityCheck: Task<Void, Never>?

    public init(container: ModelContainer, bookmarks: any BookmarkCoding = SecurityScopedBookmarks()) {
        self.container = container
        self.context = container.mainContext
        self.bookmarks = bookmarks
        reload()
        Task { [weak self] in await self?.refreshAvailability() }
    }

    /// The on-disk catalog in the app's Application Support container.
    public static func persistent() throws -> PhotoLibrary {
        try PhotoLibrary(container: ModelContainer(for: PhotoAsset.self))
    }

    /// An empty catalog that is never written to disk (tests, previews).
    public static func inMemory(bookmarks: any BookmarkCoding = SecurityScopedBookmarks()) throws -> PhotoLibrary {
        let configuration = ModelConfiguration(isStoredInMemoryOnly: true)
        let container = try ModelContainer(for: PhotoAsset.self, configurations: configuration)
        return PhotoLibrary(container: container, bookmarks: bookmarks)
    }

    // MARK: Import

    /// Adds the images in `urls` (files or folders) to the catalog. Files already in the
    /// catalog are skipped. Scanning and bookmarking run off the main actor.
    @discardableResult
    public func importPhotos(_ urls: [URL]) async throws -> ImportSummary {
        isImporting = true
        defer { isImporting = false }

        let knownPaths = Set(assets.map(\.originalPath))
        let bookmarks = self.bookmarks
        let prepared = try await Task.detached(priority: .userInitiated) {
            try ImportWorker.prepare(urls, knownPaths: knownPaths, bookmarks: bookmarks)
        }.value

        let now = Date.now
        var added: [PhotoAsset] = []
        for candidate in prepared.candidates {
            let asset = PhotoAsset(
                bookmarkData: candidate.bookmarkData, originalPath: candidate.path, fileName: candidate.fileName,
                importDate: now, captureDate: candidate.captureDate, isRAW: candidate.isRAW)
            context.insert(asset)
            added.append(asset)
        }
        try context.save()
        reload()
        // Just imported, so reachable. A check still running adds them too (see there).
        availableIDs?.formUnion(added.map(\.id))
        logger.info("Imported \(added.count) photos, skipped \(prepared.skipped.count)")
        return ImportSummary(added: added, skipped: prepared.skipped)
    }

    /// Imports a single file (e.g. from "Open With") and returns its catalog entry, existing or new.
    public func asset(importing url: URL) async throws -> PhotoAsset? {
        try await importPhotos([url])
        let path = ImportWorker.normalizedPath(of: url)
        return assets.first { $0.originalPath == path }
    }

    // MARK: Access

    /// Resolves the asset's bookmark to a file URL. The caller starts security-scoped access
    /// (e.g. via `SecurityScopedAccess`). Stale bookmarks are refreshed.
    public func resolveURL(of asset: PhotoAsset) throws -> URL {
        let resolved: (url: URL, isStale: Bool)
        do {
            resolved = try bookmarks.resolve(asset.bookmarkData)
        } catch {
            logger.error("Bookmark resolution failed: \(error.localizedDescription, privacy: .public)")
            throw LibraryError.fileMissing(asset.fileName)
        }
        if resolved.isStale {
            refreshBookmark(of: asset, at: resolved.url)
        }
        return resolved.url
    }

    // MARK: Availability

    /// Checks which originals can be reached right now (e.g. after a drive was connected or
    /// disconnected) and updates `availableIDs`. Resolving the bookmarks runs off the main
    /// actor and never mounts a drive.
    public func refreshAvailability() async {
        let previous = availabilityCheck
        let check = Task { [weak self] in
            await previous?.value
            await self?.checkAvailability()
        }
        availabilityCheck = check
        await check.value
    }

    private func checkAvailability() async {
        let entries = assets.map { (id: $0.id, bookmark: $0.bookmarkData) }
        let bookmarks = self.bookmarks
        let reachable = await Task.detached(priority: .utility) {
            Set(entries.filter { bookmarks.isReachable($0.bookmark) }.map(\.id))
        }.value
        // Photos imported while the check ran were not checked, but are reachable.
        let checked = Set(entries.map(\.id))
        let importedMeanwhile = Set(assets.map(\.id)).subtracting(checked)
        let available = reachable.union(importedMeanwhile)
        if available != availableIDs {
            availableIDs = available
            let hidden = assets.count - available.count
            logger.info("\(hidden) photos are unavailable (original not reachable)")
        }
    }

    // MARK: Edits

    /// The saved edit of `asset`, or a neutral recipe if it has none.
    /// Throws if the stored recipe cannot be read, e.g. because a newer app version wrote it.
    public func recipe(for asset: PhotoAsset) throws -> EditRecipe {
        guard let data = asset.recipeData else { return EditRecipe() }
        return try RecipeCoder.decode(data)
    }

    /// Stores `recipe` as the edit of `asset`. A neutral recipe removes the edit.
    /// The original file is never touched.
    public func saveRecipe(_ recipe: EditRecipe, for asset: PhotoAsset) throws {
        let data = recipe.isNeutral ? nil : try RecipeCoder.encode(recipe)
        guard data != asset.recipeData else { return }
        asset.recipeData = data
        try context.save()
    }

    /// All edit versions of `asset`. The active one always holds the saved edit (`recipe(for:)`),
    /// so a photo without stored versions has exactly one.
    public func versions(for asset: PhotoAsset) throws -> EditVersionSet {
        let recipe = try recipe(for: asset)
        guard let data = asset.versionsData else { return EditVersionSet(recipe: recipe) }
        var set = try EditVersionCoder.decode(data)
        set.updateActive(recipe)
        return set
    }

    /// Stores the versions of `asset`: the active edit as its recipe (thumbnails, "Edited"),
    /// all versions only when there are several. The original file is never touched.
    public func saveVersions(_ set: EditVersionSet, for asset: PhotoAsset) throws {
        let recipe = set.active.recipe
        let recipeData = recipe.isNeutral ? nil : try RecipeCoder.encode(recipe)
        let versionsData = set.hasSeveral ? try EditVersionCoder.encode(set) : nil
        let count = set.hasSeveral ? set.versions.count : nil
        guard recipeData != asset.recipeData || versionsData != asset.versionsData || count != asset.versionCount
        else { return }
        asset.recipeData = recipeData
        asset.versionsData = versionsData
        asset.versionCount = count
        try context.save()
    }

    // MARK: Removing

    /// Removes `assets` from the catalog, including their edits. The original files are never
    /// touched: they stay where they are and can be imported again later.
    // SPEC: PRODUCT_SPEC doesn't describe deleting; removing only the catalog entry follows
    // rule 1 in CLAUDE.md (originals are never modified).
    public func remove(_ assets: [PhotoAsset]) throws {
        guard !assets.isEmpty else { return }
        for asset in assets {
            context.delete(asset)
        }
        try context.save()
        reload()
        logger.info("Removed \(assets.count) photos from the library")
    }

    // MARK: Private

    private func refreshBookmark(of asset: PhotoAsset, at url: URL) {
        let didStart = url.startAccessingSecurityScopedResource()
        defer { if didStart { url.stopAccessingSecurityScopedResource() } }
        do {
            asset.bookmarkData = try bookmarks.bookmark(for: url)
            asset.originalPath = ImportWorker.normalizedPath(of: url)
            asset.fileName = url.lastPathComponent
            try context.save()
        } catch {
            logger.error("Could not refresh stale bookmark: \(error.localizedDescription, privacy: .public)")
        }
    }

    private func reload() {
        let descriptor = FetchDescriptor<PhotoAsset>(
            sortBy: [SortDescriptor(\.importDate, order: .reverse), SortDescriptor(\.fileName)])
        do {
            assets = try context.fetch(descriptor)
        } catch {
            logger.error("Catalog fetch failed: \(error.localizedDescription, privacy: .public)")
            assets = []
        }
    }
}

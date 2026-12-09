import AppKit
import EditModel
import EditorUI
import Foundation
import Library
import LibraryUI
import MediaIO
import Observation
import os

/// App-level state: the photo catalog and which photo (if any) is open in the editor.
@MainActor
@Observable
final class AppModel {
    struct AlertContent {
        let title: String
        let message: String
    }

    let library: PhotoLibrary
    let thumbnails = ThumbnailCache()
    var session: EditorSession?
    /// Catalog entry of the photo in `session`; its edit is saved there.
    private var openAsset: PhotoAsset?
    /// Pending debounced save of the open photo's edit.
    private var pendingSave: Task<Void, Never>?
    /// Saves this long after the last change (docs/ARCHITECTURE.md §3.4).
    private static let saveDelay = Duration.milliseconds(500)
    var isImporterPresented = false
    var alert: AlertContent?
    /// Photos selected in the library grid (⌘-click). Only IDs, so a removed photo is never referenced.
    var librarySelection: Set<UUID> = []
    /// Photos waiting for the user to confirm their removal from the library.
    var pendingRemoval: Set<UUID>?
    /// Minimum cell size of the library grid (toolbar slider, ⌘+ / ⌘−); kept across launches.
    var libraryThumbnailSize: CGFloat = AppModel.storedThumbnailSize() {
        didSet { UserDefaults.standard.set(Double(libraryThumbnailSize), forKey: Self.thumbnailSizeKey) }
    }
    /// The photo opened last; the library scrolls to it when it comes back.
    private(set) var lastOpenedAssetID: UUID?

    private static let thumbnailSizeKey = "library.thumbnailSize"

    private static func storedThumbnailSize() -> CGFloat {
        let stored = UserDefaults.standard.double(forKey: thumbnailSizeKey)
        return stored > 0 ? LibraryThumbnailSize.clamped(stored) : LibraryThumbnailSize.standard
    }

    func growLibraryThumbnails() {
        libraryThumbnailSize = LibraryThumbnailSize.larger(than: libraryThumbnailSize)
    }

    func shrinkLibraryThumbnails() {
        libraryThumbnailSize = LibraryThumbnailSize.smaller(than: libraryThumbnailSize)
    }

    @ObservationIgnored private let logger = Logger(subsystem: "com.fotoeditor.app", category: "App")

    init() {
        do {
            library = try PhotoLibrary.persistent()
        } catch {
            // Keep the app usable for this launch; imports just won't survive a relaunch.
            logger.fault("Catalog could not be opened: \(error.localizedDescription, privacy: .public)")
            do {
                library = try PhotoLibrary.inMemory()
            } catch {
                preconditionFailure("An in-memory SwiftData store must always be creatable: \(error)")
            }
        }
        // Quitting with a photo open must not lose its edit.
        NotificationCenter.default.addObserver(
            forName: NSApplication.willTerminateNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.saveOpenPhoto() }
        }
        // Photos on a drive that is disconnected disappear from the library and come back when
        // it is connected again (PhotoLibrary.refreshAvailability).
        let workspaceCenter = NSWorkspace.shared.notificationCenter
        for name in [
            NSWorkspace.didMountNotification, NSWorkspace.didUnmountNotification,
            NSWorkspace.didRenameVolumeNotification,
        ] {
            workspaceCenter.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.refreshAvailability() }
            }
        }
    }

    // MARK: Availability

    /// Rechecks which originals are reachable and drops hidden photos from the selection, so
    /// "Remove from Library" never acts on photos the user can't see.
    func refreshAvailability() {
        Task {
            await library.refreshAvailability()
            if let available = library.availableIDs {
                librarySelection.formIntersection(available)
            }
        }
    }

    // MARK: Import (never opens)

    /// Adds files or folders to the library without opening anything (drag & drop, import panel).
    func importPhotos(_ urls: [URL]) {
        Task {
            do {
                let summary = try await library.importPhotos(urls)
                reportSkipped(summary.skipped)
            } catch {
                showImportError(error)
            }
        }
    }

    // MARK: Open

    /// Opens a library photo in the editor. The only way to open a photo from the start screen.
    func open(_ asset: PhotoAsset) {
        // A second click while the library fades out (double click) must not replace the
        // session that is already loading this photo.
        if session != nil, openAsset?.id == asset.id { return }
        saveOpenPhoto()
        do {
            let url = try library.resolveURL(of: asset)
            let recipe = try library.recipe(for: asset)
            let session = EditorSession(url: url, recipe: recipe)
            session.onRecipeChange = { [weak self] _ in self?.scheduleSave() }
            self.session = session
            openAsset = asset
            lastOpenedAssetID = asset.id
        } catch {
            alert = AlertContent(
                title: String(localized: "Photo could not be opened"), message: error.localizedDescription)
        }
    }

    /// Finder "Open With" / `open -a FotoEditor photo.jpg`: the user explicitly asked to open
    /// this file, so it is imported and opened.
    func importAndOpen(_ url: URL) {
        Task {
            do {
                guard let asset = try await library.asset(importing: url) else {
                    alert = AlertContent(
                        title: String(localized: "Photo could not be opened"),
                        message: String(localized: "“\(url.lastPathComponent)” is not a supported image format."))
                    return
                }
                open(asset)
            } catch {
                showImportError(error)
            }
        }
    }

    // MARK: Remove from library

    /// Asks to confirm removing these photos from the library (`pendingRemoval`).
    func requestRemoval(_ ids: Set<UUID>) {
        let existing = ids.intersection(library.availableAssets.map(\.id))
        guard !existing.isEmpty else { return }
        pendingRemoval = existing
    }

    /// Removes the confirmed photos from the catalog. Their original files stay untouched.
    func confirmRemoval() {
        guard let ids = pendingRemoval else { return }
        pendingRemoval = nil
        // A photo open in the editor is saved and closed first, so no pending save writes to a
        // removed catalog entry.
        if let openAsset, ids.contains(openAsset.id) {
            closePhoto()
        }
        do {
            try library.remove(library.assets.filter { ids.contains($0.id) })
        } catch {
            logger.error("Removing photos failed: \(error.localizedDescription, privacy: .public)")
            alert = AlertContent(
                title: String(localized: "Photos could not be removed"), message: error.localizedDescription)
            return
        }
        librarySelection.subtract(ids)
        let thumbnails = self.thumbnails
        Task { await thumbnails.evict(ids: ids) }
    }

    /// Back to the library. The edit is saved first.
    func closePhoto() {
        saveOpenPhoto()
        session = nil
        openAsset = nil
    }

    /// Saves the edit shortly after the last change, so a crash loses at most that interval.
    private func scheduleSave() {
        pendingSave?.cancel()
        pendingSave = Task { [weak self] in
            try? await Task.sleep(for: Self.saveDelay)
            guard !Task.isCancelled, let self, let session = self.session else { return }
            self.persist(session.recipe)
        }
    }

    /// Writes the open photo's recipe to the catalog and ends the session's editing.
    private func saveOpenPhoto() {
        guard let session else { return }
        persist(session.close())
    }

    /// The original file is never touched; only the catalog entry changes.
    private func persist(_ recipe: EditRecipe) {
        pendingSave?.cancel()
        pendingSave = nil
        guard let openAsset else { return }
        do {
            try library.saveRecipe(recipe, for: openAsset)
        } catch {
            logger.error("Saving the edit failed: \(error.localizedDescription, privacy: .public)")
            alert = AlertContent(
                title: String(localized: "Edit could not be saved"), message: error.localizedDescription)
        }
    }

    // MARK: Private

    private func reportSkipped(_ skipped: [URL]) {
        guard !skipped.isEmpty else { return }
        let names = skipped.map(\.lastPathComponent).joined(separator: ", ")
        alert = AlertContent(
            title: String(localized: "Some files were not imported"),
            message: String(localized: "Not a supported image or not readable: \(names)"))
    }

    private func showImportError(_ error: any Error) {
        guard !(error is CancellationError) else { return }
        alert = AlertContent(title: String(localized: "Import failed"), message: error.localizedDescription)
    }
}

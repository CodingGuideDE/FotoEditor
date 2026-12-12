import AppKit
import EditModel
import EditorUI
import Foundation
import Library
import LibraryUI
import MediaIO
import Observation
import RenderEngine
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
    /// Decoded previews shared by all editor sessions: the open photo and its neighbors in the
    /// filmstrip, so switching to the next or previous photo shows it at once.
    @ObservationIgnored private let renderService = RenderService(capacity: 3)
    /// Decodes the open photo's neighbors in the background; replaced when another photo opens.
    @ObservationIgnored private var prefetchTask: Task<Void, Never>?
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

    /// The photo `offset` places after the open one in the library's order (filmstrip, ← / →).
    func adjacentPhoto(_ offset: Int) -> PhotoAsset? {
        guard session != nil, let id = openAsset?.id else { return nil }
        let photos = LibraryDisplayOrder.photos(in: library, containing: id)
        return LibraryArrangement.neighbor(of: id, offset: offset, in: photos)
    }

    /// Opens the next (`1`) or previous (`-1`) photo without leaving the editor.
    func openAdjacentPhoto(_ offset: Int) {
        if let asset = adjacentPhoto(offset) { switchPhoto(to: asset) }
    }

    /// Opens another photo from the filmstrip; the editor keeps the selected tool. Cropping
    /// isn't carried over: it belongs to the photo it started on.
    func switchPhoto(to asset: PhotoAsset) {
        let tool = session?.selectedTool
        open(asset)
        if let tool, tool != .crop, let session, openAsset?.id == asset.id {
            session.selectedTool = tool
        }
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
            let versions = try library.versions(for: asset)
            let session = EditorSession(
                url: url, recipe: versions.active.recipe, versions: versions, renderService: renderService)
            session.onRecipeChange = { [weak self] _ in self?.scheduleSave() }
            self.session = session
            openAsset = asset
            lastOpenedAssetID = asset.id
            prefetchNeighbors(of: url)
        } catch {
            alert = AlertContent(
                title: String(localized: "Photo could not be opened"), message: error.localizedDescription)
        }
    }

    /// Decodes the photos before and after `url` in the filmstrip once `url` itself is decoded
    /// (sharing that decode with the editor, so it never competes with opening the photo).
    private func prefetchNeighbors(of url: URL) {
        prefetchTask?.cancel()
        let neighbors = [1, -1].compactMap { adjacentPhoto($0) }.compactMap { try? library.resolveURL(of: $0) }
        let service = renderService
        let size = EditorSession.previewMaxPixelSize
        prefetchTask = Task.detached(priority: .utility) {
            // The session holds access to the open photo; this only waits for its decode.
            await service.prefetch(url, maxPixelSize: size)
            for neighbor in neighbors {
                guard !Task.isCancelled else { return }
                let isAccessing = neighbor.startAccessingSecurityScopedResource()
                await service.prefetch(neighbor, maxPixelSize: size)
                if isAccessing { neighbor.stopAccessingSecurityScopedResource() }
            }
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

    /// The photo currently zooming from the editor back into its thumbnail (RootView).
    var closeZoom: PhotoCloseZoom?
    @ObservationIgnored private var isPreparingClose = false

    /// Back to the library, with the photo zooming into its thumbnail (DESIGN_GUIDELINES.md §3.4).
    /// Waits briefly for a picture of the edit; without one (or with Reduce Motion, while
    /// cropping or zoomed in) it only crossfades.
    func requestClose() {
        guard let session, !isPreparingClose else { return }
        guard !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion,
            let frame = session.photoFrame, let assetID = openAsset?.id
        else {
            closePhoto()
            return
        }
        isPreparingClose = true
        Task {
            let image = await Self.snapshot(of: session)
            isPreparingClose = false
            // Something else closed or replaced the photo meanwhile.
            guard self.session === session else { return }
            if let image {
                closeZoom = PhotoCloseZoom(assetID: assetID, image: image, frame: frame)
            }
            closePhoto()
        }
    }

    /// The edit as the canvas shows it, or `nil` if rendering it takes longer than
    /// `PhotoCloseZoom.snapshotTimeout` (the render keeps running; its result is dropped).
    private static func snapshot(of session: EditorSession) async -> CGImage? {
        await withCheckedContinuation { continuation in
            let gate = ResumeOnce(continuation)
            Task { @MainActor in
                gate.resume(await session.snapshot(maxPixelSize: PhotoCloseZoom.snapshotPixelSize))
            }
            Task { @MainActor in
                try? await Task.sleep(for: PhotoCloseZoom.snapshotTimeout)
                gate.resume(nil)
            }
        }
    }

    /// Back to the library at once. The edit is saved first.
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
            self.persist(session.currentVersions)
        }
    }

    /// Writes the open photo's recipe to the catalog and ends the session's editing.
    private func saveOpenPhoto() {
        guard let session else { return }
        session.close()
        persist(session.currentVersions)
    }

    /// The original file is never touched; only the catalog entry changes.
    private func persist(_ versions: EditVersionSet) {
        pendingSave?.cancel()
        pendingSave = nil
        guard let openAsset else { return }
        do {
            try library.saveVersions(versions, for: openAsset)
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

/// Resumes a continuation with the first value it gets; later ones are ignored.
@MainActor
private final class ResumeOnce {
    private var continuation: CheckedContinuation<CGImage?, Never>?

    init(_ continuation: CheckedContinuation<CGImage?, Never>) {
        self.continuation = continuation
    }

    func resume(_ value: CGImage?) {
        continuation?.resume(returning: value)
        continuation = nil
    }
}

import EditorUI
import Library
import LibraryUI
import MediaIO
import SwiftUI

/// Switches between the library (start screen) and the editor, and handles importing files.
struct RootView: View {
    @Bindable var model: AppModel
    @State private var isDropTargeted = false
    /// The thumbnail currently zooming into the editor, if any.
    @State private var zoomOrigin: PhotoOpenOrigin?
    /// Where the thumbnail of a closing photo lies, once the library reported it.
    @State private var closeTarget: CGRect?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Group {
            if let session = model.session {
                EditorView(session: session, onClose: model.requestClose) {
                    Filmstrip(
                        library: model.library, thumbnails: model.thumbnails, currentID: model.lastOpenedAssetID,
                        onSelect: model.switchPhoto)
                }
                .id(ObjectIdentifier(session))
                .transition(.opacity)
            } else {
                LibraryView(
                    library: model.library, thumbnails: model.thumbnails, isDropTargeted: isDropTargeted,
                    selection: $model.librarySelection, thumbnailSize: $model.libraryThumbnailSize,
                    scrollTarget: model.lastOpenedAssetID,
                    zoomTarget: model.closeZoom?.assetID,
                    onZoomTargetFrame: { closeTarget = $0 },
                    onImport: { model.isImporterPresented = true },
                    onOpen: open,
                    onRemove: model.requestRemoval
                )
                .transition(.opacity)
            }
        }
        .animation(OpenZoomOverlay.screenSwitch, value: model.session == nil)
        .overlay {
            if let zoomOrigin, let session = model.session {
                OpenZoomOverlay(
                    origin: zoomOrigin, canvasFrame: session.canvasFrame,
                    isReady: session.hasPresentedPhoto || session.loadError != nil
                ) { self.zoomOrigin = nil }
            }
            if let closeZoom = model.closeZoom {
                CloseZoomOverlay(zoom: closeZoom, target: closeTarget) {
                    model.closeZoom = nil
                    closeTarget = nil
                }
                .id(closeZoom.id)
            }
        }
        .fileImporter(
            isPresented: $model.isImporterPresented,
            allowedContentTypes: SupportedFormats.importTypes + [.folder],
            allowsMultipleSelection: true
        ) { result in
            if case .success(let urls) = result {
                model.importPhotos(urls)
            }
        }
        // Dropping only adds photos to the library; opening is a click on the thumbnail.
        .dropDestination(for: URL.self) { urls, _ in
            guard !urls.isEmpty else { return false }
            model.importPhotos(urls)
            return true
        } isTargeted: {
            isDropTargeted = $0
        }
        // Finder "Open With" / `open -a FotoEditor photo.jpg`
        .onOpenURL { url in model.importAndOpen(url) }
        .confirmationDialog(
            removalTitle,
            isPresented: Binding(get: { model.pendingRemoval != nil }, set: { if !$0 { model.pendingRemoval = nil } }),
            titleVisibility: .visible
        ) {
            Button("Remove from Library", role: .destructive) { model.confirmRemoval() }
            Button("Cancel", role: .cancel) { model.pendingRemoval = nil }
        } message: {
            Text("The original files stay on your Mac. Their edits in FotoEditor are lost.")
        }
        .alert(
            model.alert?.title ?? "",
            isPresented: Binding(get: { model.alert != nil }, set: { if !$0 { model.alert = nil } })
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(model.alert?.message ?? "")
        }
    }

    /// Opens the photo; the thumbnail zooms into the editor unless Reduce Motion is on.
    private func open(_ asset: PhotoAsset, from origin: PhotoOpenOrigin) {
        // The fading library still takes clicks; a double click must not open the photo twice.
        guard model.session == nil else { return }
        if !reduceMotion, origin.image != nil, origin.frame != .zero {
            zoomOrigin = origin
        }
        model.open(asset)
        if model.session == nil {
            zoomOrigin = nil
        }
    }

    private var removalTitle: String {
        let count = model.pendingRemoval?.count ?? 0
        if count == 1, let id = model.pendingRemoval?.first,
            let name = model.library.assets.first(where: { $0.id == id })?.fileName
        {
            return String(localized: "Remove “\(name)” from the library?")
        }
        return String(localized: "Remove \(count) photos from the library?")
    }
}

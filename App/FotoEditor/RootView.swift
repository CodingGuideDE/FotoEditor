import EditorUI
import LibraryUI
import MediaIO
import SwiftUI

/// Switches between the welcome screen and the editor, and handles opening files.
struct RootView: View {
    @Bindable var model: AppModel
    @State private var isDropTargeted = false

    var body: some View {
        Group {
            if let session = model.session {
                EditorView(session: session, onClose: model.closePhoto)
                    .id(session.url)
            } else {
                WelcomeView(isDropTargeted: isDropTargeted) {
                    model.isImporterPresented = true
                }
                .navigationTitle("FotoEditor")
            }
        }
        .fileImporter(
            isPresented: $model.isImporterPresented,
            allowedContentTypes: SupportedFormats.importTypes
        ) { result in
            if case .success(let url) = result {
                model.open(url)
            }
        }
        .dropDestination(for: URL.self) { urls, _ in
            guard let url = urls.first else { return false }
            model.open(url)
            return true
        } isTargeted: { isDropTargeted = $0 }
        // Finder "Open With" / `open -a FotoEditor photo.jpg`
        .onOpenURL { url in model.open(url) }
        .alert(
            "Photo could not be opened",
            isPresented: Binding(get: { model.alertMessage != nil }, set: { if !$0 { model.alertMessage = nil } })
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(model.alertMessage ?? "")
        }
    }
}

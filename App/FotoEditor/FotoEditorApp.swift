import RenderEngine
import SwiftUI

@main
struct FotoEditorApp: App {
    @State private var model = AppModel()

    init() {
        // Compile Core Image kernels in the background so the first edit doesn't stall (ADR-008).
        Task { await KernelLibrary.warmUp() }
    }

    var body: some Scene {
        Window("FotoEditor", id: "main") {
            RootView(model: model)
                .frame(minWidth: 1024, minHeight: 700)
        }
        .windowToolbarStyle(.unified)
        .commands {
            FileCommands(model: model)
            LibraryCommands(model: model)
            EditorCommands()
        }
    }
}

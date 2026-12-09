import SwiftUI

/// View menu entries of the library: thumbnail size (DESIGN_GUIDELINES.md §2.2). They share
/// ⌘+ / ⌘− with the editor's zoom; only one of the two is enabled at a time.
struct LibraryCommands: Commands {
    let model: AppModel

    var body: some Commands {
        CommandGroup(after: .toolbar) {
            Button("Larger Thumbnails") {
                model.growLibraryThumbnails()
            }
            .keyboardShortcut("+")
            .disabled(model.session != nil)
            Button("Smaller Thumbnails") {
                model.shrinkLibraryThumbnails()
            }
            .keyboardShortcut("-")
            .disabled(model.session != nil)
        }
    }
}

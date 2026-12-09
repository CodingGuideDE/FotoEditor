import EditorUI
import SwiftUI

/// View menu entries of the library: thumbnail size (DESIGN_GUIDELINES.md §2.2). They share
/// ⌘+ / ⌘− with the editor's zoom; only one of the two is enabled at a time. Also moving through
/// the library from the editor: filmstrip and next/previous photo (§2.1, §6).
struct LibraryCommands: Commands {
    let model: AppModel
    @AppStorage(EditorLayout.showsFilmstripKey) private var showsFilmstrip = true

    /// Keys without modifiers belong to a text field being typed in, and ← / → to a focused
    /// slider, so they are off meanwhile.
    private var areBareKeysFree: Bool {
        guard let session = model.session else { return false }
        return !session.isEditingText && !session.isArrowKeyControlFocused
    }

    var body: some Commands {
        CommandMenu("Photo") {
            Button("Next Photo") {
                model.openAdjacentPhoto(1)
            }
            .keyboardShortcut(.rightArrow, modifiers: [])
            .disabled(!areBareKeysFree || model.adjacentPhoto(1) == nil)
            Button("Previous Photo") {
                model.openAdjacentPhoto(-1)
            }
            .keyboardShortcut(.leftArrow, modifiers: [])
            .disabled(!areBareKeysFree || model.adjacentPhoto(-1) == nil)
        }

        CommandGroup(after: .toolbar) {
            Button(showsFilmstrip ? "Hide Filmstrip" : "Show Filmstrip") {
                showsFilmstrip.toggle()
            }
            .keyboardShortcut("f", modifiers: [])
            .disabled(model.session == nil || model.session?.isEditingText == true)
            Divider()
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

import SwiftUI

/// File menu: import photos into the library and close the open photo.
struct FileCommands: Commands {
    let model: AppModel

    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            // Importing never opens a photo; photos are opened from the library grid.
            Button("Import Photos…") {
                model.isImporterPresented = true
            }
            .keyboardShortcut("i", modifiers: [.command, .shift])

            Button("Close Photo") {
                // While cropping, Esc cancels the crop instead (DESIGN_GUIDELINES.md §5); while a
                // mask is edited, it deselects the mask, so the tools edit the whole photo again.
                if model.session?.cancelCrop() != true, model.session?.deselectMask() != true {
                    model.requestClose()
                }
            }
            .keyboardShortcut(.escape, modifiers: [])
            // While a mask name is typed, Esc discards the name instead.
            .disabled(model.session == nil || model.session?.isEditingText == true)
        }

        CommandGroup(after: .pasteboard) {
            Divider()
            // Removes only the catalog entries; the original files stay (asks for confirmation).
            Button("Remove from Library") {
                model.requestRemoval(model.librarySelection)
            }
            .keyboardShortcut(.delete, modifiers: .command)
            .disabled(model.session != nil || model.librarySelection.isEmpty)
        }
    }
}

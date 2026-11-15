import SwiftUI

/// File menu: open and close photos.
struct FileCommands: Commands {
    let model: AppModel

    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button("Open Photo…") {
                model.isImporterPresented = true
            }
            .keyboardShortcut("o")

            Button("Close Photo") {
                model.closePhoto()
            }
            .keyboardShortcut(.escape, modifiers: [])
            .disabled(model.session == nil)
        }
    }
}

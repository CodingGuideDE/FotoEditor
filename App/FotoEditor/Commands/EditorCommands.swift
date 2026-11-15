import EditorUI
import SwiftUI

/// Editor menus. All shortcuts from DESIGN_GUIDELINES.md §6 must appear here.
struct EditorCommands: Commands {
    @FocusedValue(EditorSession.self) private var session

    var body: some Commands {
        CommandGroup(after: .undoRedo) {
            Divider()
            Button("Reset All Adjustments") {
                session?.resetAll(actionName: String(localized: "Reset All Adjustments"))
            }
            .keyboardShortcut("r", modifiers: [.command, .shift])
            .disabled(session == nil)
        }

        CommandGroup(after: .toolbar) {
            Button("Show Original") {
                session?.isShowingOriginal.toggle()
            }
            // Holding the key is handled by the editor's key monitor; listed here for discoverability.
            .keyboardShortcut("\\", modifiers: [])
            .disabled(session == nil)
            Divider()
        }

        CommandMenu("Tools") {
            ForEach(EditorTool.allCases) { tool in
                Button(tool.title) {
                    session?.selectedTool = tool
                }
                .keyboardShortcut(KeyEquivalent(tool.shortcut), modifiers: [])
            }
            .disabled(session == nil)
        }
    }
}

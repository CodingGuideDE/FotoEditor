import EditorUI
import SwiftUI

/// Editor menus. All shortcuts from DESIGN_GUIDELINES.md §6 must appear here.
struct EditorCommands: Commands {
    @FocusedValue(EditorSession.self) private var session

    /// Shortcuts without modifier keys would eat the characters typed into a text field (e.g. a
    /// mask name), so they are off while one is edited.
    private var isTyping: Bool { session?.isEditingText ?? false }

    var body: some Commands {
        CommandGroup(after: .saveItem) {
            Button("Export…") {
                session?.isExportPresented = true
            }
            .keyboardShortcut("e", modifiers: [.command, .shift])
            .disabled(session?.source == nil)
        }

        CommandGroup(after: .undoRedo) {
            Divider()
            Button("Reset All Adjustments") {
                session?.resetAll(actionName: String(localized: "Reset All Adjustments"))
            }
            .keyboardShortcut("r", modifiers: [.command, .shift])
            .disabled(session == nil)

            // Edit versions (toolbar "Versions"): a copy of the current edit to try something else.
            Button("New Version") {
                session?.addVersion(fromOriginal: false)
            }
            .keyboardShortcut("d", modifiers: .command)
            .disabled(session == nil)
        }

        CommandGroup(after: .toolbar) {
            Button("Show Original") {
                session?.isShowingOriginal.toggle()
            }
            // Holding the key is handled by the editor's key monitor; listed here for discoverability.
            .keyboardShortcut("\\", modifiers: [])
            .disabled(session == nil || isTyping)
            Button("Show Clipping") {
                session?.toggleClippingOverlay()
            }
            .keyboardShortcut("j", modifiers: [])
            .disabled(session?.source == nil || isTyping)
            Divider()
            Button("Zoom In") {
                session?.zoomIn()
            }
            .keyboardShortcut("+")
            .disabled(!(session?.canZoom ?? false))
            Button("Zoom Out") {
                session?.zoomOut()
            }
            .keyboardShortcut("-")
            .disabled(!(session?.canZoom ?? false) || (session?.viewport.isFit ?? true))
            Button("Fit in Window") {
                session?.zoomToFit()
            }
            .keyboardShortcut("0")
            .disabled(!(session?.canZoom ?? false))
            Button("Actual Size") {
                session?.zoomToActualPixels()
            }
            .keyboardShortcut("1")
            .disabled(!(session?.canZoom ?? false))
            Divider()
        }

        CommandMenu("Tools") {
            ForEach(EditorTool.allCases) { tool in
                Button(tool.title) {
                    session?.selectedTool = tool
                }
                .keyboardShortcut(KeyEquivalent(tool.shortcut), modifiers: [])
            }
            .disabled(session == nil || isTyping)
            Divider()
            Button("Rotate Left") {
                session?.rotate(clockwise: false)
            }
            .keyboardShortcut("[", modifiers: [.command])
            .disabled(session?.source == nil)
            Button("Rotate Right") {
                session?.rotate(clockwise: true)
            }
            .keyboardShortcut("]", modifiers: [.command])
            .disabled(session?.source == nil)
            Button("Flip Horizontal") {
                session?.flipHorizontally()
            }
            .disabled(session?.source == nil)
            Button("Flip Vertical") {
                session?.flipVertically()
            }
            .disabled(session?.source == nil)
            Divider()
            Button("Apply Crop") {
                session?.applyCrop()
            }
            .keyboardShortcut(.return, modifiers: [])
            .disabled(session?.selectedTool != .crop || isTyping)
            Button("Cancel Crop") {
                session?.cancelCrop()
            }
            .disabled(session?.selectedTool != .crop)
            Divider()
            Button("Show Mask Overlay") {
                session?.maskEditing.isOverlayVisible.toggle()
            }
            .keyboardShortcut("o", modifiers: [])
            .disabled(session?.selectedTool != .masks || isTyping)
            Button("Decrease Brush Size") {
                session?.maskEditing.stepBrushRadius(larger: false)
            }
            .keyboardShortcut("[", modifiers: [])
            .disabled(session?.selectedTool != .masks || isTyping)
            Button("Increase Brush Size") {
                session?.maskEditing.stepBrushRadius(larger: true)
            }
            .keyboardShortcut("]", modifiers: [])
            .disabled(session?.selectedTool != .masks || isTyping)
        }
    }
}

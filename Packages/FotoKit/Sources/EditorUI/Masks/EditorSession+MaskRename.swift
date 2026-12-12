import EditModel
import Foundation

/// Renaming masks in the mask list. The name is part of the recipe, so a rename is one undo step.
extension EditorSession {
    /// `true` while text is typed into the inspector (e.g. a mask name). Menu shortcuts without
    /// modifier keys (tools 1–9, `M`, `O`, `\`, Return, Esc) must be off then, or typing a name
    /// would switch tools or close the photo.
    public var isEditingText: Bool {
        maskEditing.renamingMaskID != nil || renamingVersionID != nil || isSavePresetPresented
    }

    /// Shows the name field for `id` in the mask list.
    public func beginRenamingMask(_ id: UUID) {
        guard mask(id) != nil else { return }
        maskEditing.renamingMaskID = id
    }

    /// Ends the name field without changing the name (Esc).
    public func cancelRenamingMask() {
        maskEditing.renamingMaskID = nil
    }

    /// Sets the name of mask `id` and ends the name field. Leading and trailing spaces are
    /// removed; an empty name keeps the old one, so a mask never ends up without a name.
    public func renameMask(_ id: UUID, to name: String, actionName: String) {
        if maskEditing.renamingMaskID == id { maskEditing.renamingMaskID = nil }
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let current = mask(id), current.name != trimmed else { return }
        changeMask(id, actionName: actionName) { $0.name = trimmed }
    }
}

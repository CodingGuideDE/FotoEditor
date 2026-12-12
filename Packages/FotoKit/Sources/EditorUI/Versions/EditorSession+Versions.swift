import EditModel
import Foundation

/// Edit versions of the open photo (PRODUCT_SPEC.md §8, ADR-009): several edits of the same
/// original, one of them active. Creating, switching, renaming and deleting are not undoable;
/// switching starts a fresh undo history, so an undo never changes a version that isn't shown.
extension EditorSession {
    /// The versions with the active one's current edit, as they are saved.
    public var currentVersions: EditVersionSet {
        var set = versionSet
        set.updateActive(recipe)
        return set
    }

    public var activeVersionID: UUID { versionSet.activeID }

    /// Adds a version and edits it: a copy of the current edit, or the unedited original.
    public func addVersion(fromOriginal: Bool) {
        finishPendingEditing()
        var set = currentVersions
        let version = set.add(fromOriginal ? EditRecipe() : recipe)
        versionSet = set
        replaceRecipeStartingFresh(version.recipe)
        versionsDidChange()
    }

    /// Edits version `id` instead of the active one.
    public func selectVersion(_ id: UUID) {
        guard id != versionSet.activeID else { return }
        finishPendingEditing()
        var set = currentVersions
        guard let newRecipe = set.activate(id) else { return }
        versionSet = set
        replaceRecipeStartingFresh(newRecipe)
        versionsDidChange()
    }

    public func renameVersion(_ id: UUID, to name: String) {
        var set = versionSet
        set.rename(id, to: name)
        guard set != versionSet else { return }
        versionSet = set
        versionsDidChange()
    }

    /// Deletes version `id` unless it is the last one. Deleting the active version edits its
    /// neighbor.
    public func deleteVersion(_ id: UUID) {
        var set = currentVersions
        let wasActive = id == set.activeID
        guard set.remove(id) else { return }
        if wasActive { finishPendingEditing() }
        versionSet = set
        if wasActive { replaceRecipeStartingFresh(set.active.recipe) }
        versionsDidChange()
    }

    /// Pipettes and a running mask rename belong to the edit that is being replaced.
    private func finishPendingEditing() {
        cancelCanvasPick()
        maskEditing.renamingMaskID = nil
        maskEditing.selectedMaskID = nil
        maskEditing.isOverlayVisible = false
    }

    /// Version changes are saved like edits (the app saves `currentVersions`).
    private func versionsDidChange() {
        onRecipeChange?(recipe)
    }
}

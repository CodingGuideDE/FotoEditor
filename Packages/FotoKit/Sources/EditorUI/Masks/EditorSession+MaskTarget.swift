import EditModel
import Foundation

extension EditorTool {
    /// Whether this tool edits the selected mask instead of the whole photo while a mask is
    /// selected (PRODUCT_SPEC.md §7). Presets and crop always act on the photo.
    var canEditMask: Bool {
        guard let group = adjustmentGroup else { return false }
        return LocalAdjustments.supports(group)
    }
}

/// Editing a mask with the tool panels: while a mask is selected, Light, Color, HSL, Color
/// Grading, Curves, Detail and Effects change that mask's adjustments instead of the photo's.
/// The canvas shows which mask is edited and deselects it (MaskTargetBadge); so does Esc.
extension EditorSession {
    /// The mask the tool panels edit, or `nil` when they edit the whole photo: the selected mask
    /// while the mask tool or a tool that can edit masks is active.
    public var targetMaskID: UUID? {
        guard selectedTool == .masks || selectedTool.canEditMask else { return nil }
        return selectedMask?.id
    }

    public var targetMask: LocalAdjustmentMask? {
        targetMaskID.flatMap(mask)
    }

    /// What the tool panels show and change: the target mask's adjustments as a recipe, or the
    /// photo's recipe. Changes are live; callers record undo like for the recipe itself.
    var adjustments: EditRecipe {
        get { targetMask?.adjustments.asRecipe ?? recipe }
        set {
            if let id = targetMaskID {
                hideMaskOverlay()
                updateMask(id) { $0.adjustments = LocalAdjustments(newValue) }
            } else {
                isShowingOriginal = false
                recipe = newValue
            }
        }
    }

    /// Whether `group` is changed through `adjustments` (the target mask) or on the photo itself.
    /// Geometry always belongs to the photo.
    func editsTargetMask(_ group: AdjustmentGroup) -> Bool {
        targetMaskID != nil && LocalAdjustments.supports(group)
    }

    /// Ends editing the selected mask: the tool panels edit the whole photo again. Returns
    /// `false` when no mask was being edited (Esc then closes the photo, as before).
    @discardableResult
    public func deselectMask() -> Bool {
        guard targetMaskID != nil else { return false }
        maskEditing.selectedMaskID = nil
        maskEditing.isOverlayVisible = false
        isPickingWhiteBalance = false
        isPickingHSLColor = false
        return true
    }
}

import CoreGraphics
import EditModel
import Foundation
import RenderEngine

/// White balance tools of a mask (the Color section of its adjustments): pipette and auto.
/// Like the Color panel's, but they set the mask's local temperature and tint, measured on the
/// image as the mask receives it. Each is one undo step; estimating runs off the main actor.
extension EditorSession {
    /// Sets the local white balance of mask `id` so the photo is neutral grey at `point`
    /// (Core Image coordinates of `displayImage`). A click outside the photo or on black
    /// changes nothing.
    // SPEC: The click may lie outside the mask; it only picks the color to neutralize, as in the
    // Color panel. Where the mask is soft, the spot turns only partly neutral.
    public func pickMaskWhiteBalance(_ id: UUID, at point: CGPoint, actionName: String) async {
        isPickingWhiteBalance = false
        guard let source else { return }
        guard
            let result = await WhiteBalanceSolver.picked(
                mask: id, recipe: recipe, source: source, pipeline: pipeline, at: point)
        else { return }
        setMaskWhiteBalance(result, of: id, actionName: actionName)
    }

    /// Estimates the local white balance of mask `id` from the area it covers.
    public func autoMaskWhiteBalance(_ id: UUID, actionName: String) async {
        isPickingWhiteBalance = false
        guard let source else { return }
        guard
            let result = await WhiteBalanceSolver.auto(mask: id, recipe: recipe, source: source, pipeline: pipeline)
        else { return }
        setMaskWhiteBalance(result, of: id, actionName: actionName)
    }

    private func setMaskWhiteBalance(_ result: WhiteBalanceSolver.Result, of id: UUID, actionName: String) {
        guard let current = mask(id)?.adjustments,
            current.color.temperature != result.temperature || current.color.tint != result.tint
        else { return }
        isShowingOriginal = false
        hideMaskOverlay()
        changeMask(id, actionName: actionName) { mask in
            mask.adjustments[.temperature] = result.temperature
            mask.adjustments[.tint] = result.tint
        }
    }
}

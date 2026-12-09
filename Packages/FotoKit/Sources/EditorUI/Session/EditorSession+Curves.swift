import EditModel
import Foundation

/// Curves intents. Points live in the recipe (`recipe.curves`, or the edited mask's curves); the editing rules are in
/// `CurveEditing`, so they are shared and tested in EditModel.
extension EditorSession {
    func curvePoints(_ channel: CurveChannel) -> [CurvePoint] {
        adjustments.curves[channel]
    }

    func isCurveModified(_ channel: CurveChannel) -> Bool {
        !adjustments.curves.isNeutral(channel)
    }

    /// Starts a curve drag by adding a point on the curve at `x`. Returns its index, or `nil`
    /// when no point can be added there. Undo is recorded by `endCurveEdit()`.
    func addCurvePoint(at x: Double, channel: CurveChannel) -> Int? {
        guard let (points, index) = CurveEditing.insert(at: x, into: curvePoints(channel), channel: channel)
        else { return nil }
        beginInteraction()
        isShowingOriginal = false
        adjustments.curves[channel] = points
        return index
    }

    /// Live update while dragging a point.
    func moveCurvePoint(_ index: Int, to point: CurvePoint, channel: CurveChannel) {
        beginInteraction()
        isShowingOriginal = false
        adjustments.curves[channel] = CurveEditing.move(index, to: point, in: curvePoints(channel), channel: channel)
    }

    func endCurveEdit() {
        endInteraction(actionName: String(localized: "Edit Curve", bundle: .module))
    }

    func removeCurvePoint(_ index: Int, channel: CurveChannel) {
        let points = curvePoints(channel)
        guard CurveEditing.canRemove(index, from: points, channel: channel) else { return }
        let before = recipe
        adjustments.curves[channel] = CurveEditing.remove(index, from: points, channel: channel)
        registerUndo(restoring: before, actionName: String(localized: "Remove Curve Point", bundle: .module))
    }

    func resetCurve(_ channel: CurveChannel) {
        let before = recipe
        adjustments.curves[channel] = channel.neutralPoints
        registerUndo(restoring: before, actionName: String(localized: "Reset Curve", bundle: .module))
    }
}

import EditModel
import Foundation
import Testing

@testable import EditorUI

@MainActor
struct CurveSessionTests {
    private func makeSession() -> (EditorSession, UndoManager) {
        let session = EditorSession(url: URL(fileURLWithPath: "/nonexistent/test.jpg"))
        let undoManager = UndoManager()
        undoManager.groupsByEvent = false
        session.undoManager = undoManager
        session.selectedTool = .curves
        return (session, undoManager)
    }

    /// With `groupsByEvent` off, every undoable action needs its own group (like one event).
    private func step(_ undoManager: UndoManager, _ action: () -> Void) {
        undoManager.beginUndoGrouping()
        action()
        undoManager.endUndoGrouping()
    }

    @Test func curvesToolEditsCurvesGroup() {
        #expect(EditorTool.curves.adjustmentGroup == .curves)
        #expect(EditorTool.curves.plannedMilestone == nil)
    }

    @Test func addAndDragIsOneUndoStep() throws {
        let (session, undoManager) = makeSession()
        let index = try #require(session.addCurvePoint(at: 0.5, channel: .rgb))
        session.moveCurvePoint(index, to: CurvePoint(x: 0.5, y: 0.6), channel: .rgb)
        session.moveCurvePoint(index, to: CurvePoint(x: 0.5, y: 0.7), channel: .rgb)
        step(undoManager) { session.endCurveEdit() }

        #expect(session.curvePoints(.rgb).count == 3)
        #expect(session.isCurveModified(.rgb))
        #expect(session.isModified(.curves))

        undoManager.undo()
        #expect(session.curvePoints(.rgb) == CurveChannel.rgb.neutralPoints)
        #expect(!session.isModified(.curves))
    }

    @Test func removeAndResetAreUndoable() throws {
        let (session, undoManager) = makeSession()
        let index = try #require(session.addCurvePoint(at: 0.3, channel: .hueVsSaturation))
        session.moveCurvePoint(index, to: CurvePoint(x: 0.3, y: 0.9), channel: .hueVsSaturation)
        step(undoManager) { session.endCurveEdit() }
        let edited = session.curvePoints(.hueVsSaturation)
        #expect(edited.count == 3)  // point plus two anchors

        step(undoManager) { session.removeCurvePoint(index, channel: .hueVsSaturation) }
        #expect(session.curvePoints(.hueVsSaturation).count == 2)
        undoManager.undo()
        #expect(session.curvePoints(.hueVsSaturation) == edited)

        step(undoManager) { session.resetCurve(.hueVsSaturation) }
        #expect(!session.isCurveModified(.hueVsSaturation))
        undoManager.undo()
        #expect(session.curvePoints(.hueVsSaturation) == edited)
    }

    @Test func toneEndPointsStay() {
        let (session, _) = makeSession()
        session.removeCurvePoint(0, channel: .red)
        #expect(session.curvePoints(.red) == CurveChannel.red.neutralPoints)
    }
}

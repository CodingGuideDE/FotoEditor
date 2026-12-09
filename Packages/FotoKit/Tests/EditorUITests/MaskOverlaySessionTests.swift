import CoreImage
import EditModel
import Foundation
import Testing

@testable import EditorUI
@testable import MediaIO

/// The red mask overlay shows the selection while a mask is chosen, and gets out of the way as
/// soon as its adjustments are edited, so the effect is visible.
@MainActor
struct MaskOverlaySessionTests {
    private func makeSession() -> EditorSession {
        let session = EditorSession(url: URL(fileURLWithPath: "/nonexistent/test.jpg"))
        let image = CIImage(color: CIColor(red: 0.4, green: 0.5, blue: 0.6))
            .cropped(to: CGRect(x: 0, y: 0, width: 300, height: 200))
        session.source = DecodedImage(
            image: image, isRAW: false, originalPixelSize: image.extent.size, contentType: .jpeg)
        session.selectedTool = .masks
        return session
    }

    @Test func newMaskShowsOverlay() {
        let session = makeSession()
        session.addMask(.radialGradient, actionName: "Add")
        #expect(session.maskEditing.isOverlayVisible)
    }

    @Test func editingAdjustmentsHidesOverlayAndClickingTheMaskShowsItAgain() throws {
        let session = makeSession()
        session.addMask(.brush, actionName: "Add")
        let id = try #require(session.maskEditing.selectedMaskID)

        session.setMaskValue(0.5, for: .exposure, of: id)
        #expect(!session.maskEditing.isOverlayVisible)
        #expect(session.mask(id)?.adjustments.light.exposure == 0.5)

        // Clicking the already selected mask brings the red back.
        session.selectMask(id)
        #expect(session.maskEditing.isOverlayVisible)
    }

    @Test func drawingTheMaskKeepsOverlay() throws {
        let session = makeSession()
        session.addMask(.brush, actionName: "Add")
        session.beginBrushStroke(at: NormalizedPoint(x: 0.2, y: 0.2))
        session.continueBrushStroke(to: NormalizedPoint(x: 0.4, y: 0.4))
        session.endBrushStroke(actionName: "Paint")
        #expect(session.maskEditing.isOverlayVisible)
    }

    @Test func selectingAnotherMaskShowsItsOverlay() throws {
        let session = makeSession()
        session.addMask(.brush, actionName: "Add")
        let first = try #require(session.maskEditing.selectedMaskID)
        session.addMask(.lasso, actionName: "Add")
        session.hideMaskOverlay()
        session.selectMask(first)
        #expect(session.maskEditing.selectedMaskID == first)
        #expect(session.maskEditing.isOverlayVisible)
    }
}

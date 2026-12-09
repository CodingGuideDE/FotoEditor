import CoreImage
import EditModel
import Foundation
import Testing

@testable import EditorUI
@testable import MediaIO

/// While a mask is selected, the tool panels edit that mask instead of the photo
/// (EditorSession+MaskTarget).
@MainActor
struct MaskTargetSessionTests {
    private func makeSession() throws -> (EditorSession, UUID) {
        let session = EditorSession(url: URL(fileURLWithPath: "/nonexistent/test.jpg"))
        let space = try #require(CGColorSpace(name: CGColorSpace.extendedLinearSRGB))
        let color = try #require(CIColor(red: 0.6, green: 0.2, blue: 0.2, alpha: 1, colorSpace: space))
        let image = CIImage(color: color).cropped(to: CGRect(x: 0, y: 0, width: 60, height: 40))
        session.source = DecodedImage(
            image: image, isRAW: false, originalPixelSize: image.extent.size, contentType: .jpeg)
        session.selectedTool = .masks
        session.addMask(.radialGradient, actionName: "Add")
        let id = try #require(session.maskEditing.selectedMaskID)
        return (session, id)
    }

    @Test func otherToolsEditTheSelectedMask() throws {
        let (session, id) = try makeSession()
        session.selectedTool = .light
        #expect(session.targetMaskID == id)
        session.setValue(1, for: .exposure)
        session.selectedTool = .hsl
        session.setValue(-50, for: .hsl(.red, .saturation))
        #expect(session.value(of: .exposure) == 1)
        #expect(session.recipe.light.isNeutral)
        #expect(session.recipe.hsl.isNeutral)
        let mask = try #require(session.mask(id))
        #expect(mask.adjustments.light.exposure == 1)
        #expect(mask.adjustments.hsl.red.saturation == -50)
        #expect(session.isModified(.light))
    }

    @Test func deselectingReturnsToThePhoto() throws {
        let (session, id) = try makeSession()
        session.selectedTool = .color
        #expect(session.deselectMask())
        #expect(session.targetMaskID == nil)
        #expect(!session.deselectMask(), "nothing left to deselect: Esc closes the photo again")
        session.setValue(20, for: .vibrance)
        #expect(session.recipe.color.vibrance == 20)
        #expect(try #require(session.mask(id)).adjustments.isNeutral)
    }

    /// The inspector banner's "Whole Photo" and a second click on the selected mask in the list
    /// deselect in the mask tool too.
    @Test func deselectingInTheMaskTool() throws {
        let (session, _) = try makeSession()
        #expect(session.targetMask != nil)
        #expect(session.deselectMask())
        #expect(session.targetMask == nil)
        #expect(session.maskEditing.selectedMaskID == nil)
        #expect(!session.maskEditing.isOverlayVisible)
    }

    @Test func presetsAndCropAlwaysEditThePhoto() throws {
        let (session, _) = try makeSession()
        session.selectedTool = .presets
        #expect(session.targetMaskID == nil)
        session.selectedTool = .crop
        #expect(session.targetMaskID == nil)
        // Geometry is never a mask's, even through the generic intents.
        session.selectedTool = .light
        #expect(!session.editsTargetMask(.geometry))
    }

    @Test func curvesAndResetActOnTheMaskAsOneUndoStep() throws {
        let (session, id) = try makeSession()
        let undoManager = UndoManager()
        undoManager.groupsByEvent = false
        session.undoManager = undoManager
        session.selectedTool = .curves
        undoManager.beginUndoGrouping()
        let index = try #require(session.addCurvePoint(at: 0.5, channel: .rgb))
        session.moveCurvePoint(index, to: CurvePoint(x: 0.5, y: 0.7), channel: .rgb)
        session.endCurveEdit()
        undoManager.endUndoGrouping()
        #expect(session.recipe.curves.isNeutral)
        #expect(!(try #require(session.mask(id)).adjustments.curves.isNeutral))

        undoManager.beginUndoGrouping()
        session.reset(.curves, actionName: "Reset Curves")
        undoManager.endUndoGrouping()
        #expect(try #require(session.mask(id)).adjustments.curves.isNeutral)
        undoManager.undo()
        #expect(!(try #require(session.mask(id)).adjustments.curves.isNeutral))
    }

    @Test func hslPipettePicksARangeOfTheMask() async throws {
        let (session, id) = try makeSession()
        session.selectedTool = .hsl
        session.isPickingHSLColor = true
        await session.pickHSLColor(at: CGPoint(x: 30, y: 20), actionName: "Pick")
        #expect(session.recipe.hsl.colorRanges.isEmpty)
        #expect(try #require(session.mask(id)).adjustments.hsl.colorRanges.count == 1)
        #expect(session.canAddHSLColorRange)
    }

    @Test func undoingTheMaskLeavesNoTarget() throws {
        let (session, _) = try makeSession()
        session.recipe.masks = []
        session.selectedTool = .light
        #expect(session.targetMaskID == nil)
        session.setValue(0.5, for: .exposure)
        #expect(session.recipe.light.exposure == 0.5)
    }
}

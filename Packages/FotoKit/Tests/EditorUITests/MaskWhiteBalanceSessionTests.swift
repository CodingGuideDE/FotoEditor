import CoreImage
import EditModel
import Foundation
import Testing

@testable import EditorUI
@testable import MediaIO

/// A mask's white balance tools set its local temperature and tint, never the global ones.
@MainActor
struct MaskWhiteBalanceSessionTests {
    private func makeSession() throws -> (EditorSession, UUID) {
        let session = EditorSession(url: URL(fileURLWithPath: "/nonexistent/test.jpg"))
        let space = try #require(CGColorSpace(name: CGColorSpace.extendedLinearSRGB))
        let color = try #require(CIColor(red: 0.5, green: 0.4, blue: 0.3, alpha: 1, colorSpace: space))
        let image = CIImage(color: color).cropped(to: CGRect(x: 0, y: 0, width: 60, height: 40))
        session.source = DecodedImage(
            image: image, isRAW: false, originalPixelSize: image.extent.size, contentType: .jpeg)
        let mask = LocalAdjustmentMask(
            name: "Mask",
            components: [
                MaskComponent(kind: .radialGradient(RadialGradientMask(radiusX: 2, radiusY: 2, feather: 0)))
            ])
        session.recipe.masks = [mask]
        session.selectedTool = .masks
        session.selectMask(mask.id)
        return (session, mask.id)
    }

    @Test func pipetteInMaskToolSetsTheMask() async throws {
        let (session, id) = try makeSession()
        session.isPickingWhiteBalance = true
        await session.pickWhiteBalance(at: CGPoint(x: 30, y: 20), actionName: "Pick")
        #expect(!session.isPickingWhiteBalance)
        #expect(session.recipe.color.isWhiteBalanceNeutral, "global white balance is untouched")
        #expect(try #require(session.mask(id)).adjustments.color.temperature < 0)
    }

    /// The Color panel edits the selected mask too (EditorSession+MaskTarget).
    @Test func pipetteInColorToolSetsTheSelectedMask() async throws {
        let (session, id) = try makeSession()
        session.selectedTool = .color
        await session.pickWhiteBalance(at: CGPoint(x: 30, y: 20), actionName: "Pick")
        #expect(session.recipe.color.isWhiteBalanceNeutral)
        #expect(try #require(session.mask(id)).adjustments.color.temperature < 0)
    }

    @Test func pipetteWithoutSelectedMaskSetsTheGlobalWhiteBalance() async throws {
        let (session, id) = try makeSession()
        session.selectedTool = .color
        session.deselectMask()
        await session.pickWhiteBalance(at: CGPoint(x: 30, y: 20), actionName: "Pick")
        #expect(session.recipe.color.temperature < 0)
        #expect(try #require(session.mask(id)).adjustments.isNeutral)
    }

    @Test func autoIsOneUndoStep() async throws {
        let (session, id) = try makeSession()
        let undoManager = UndoManager()
        undoManager.groupsByEvent = false
        session.undoManager = undoManager
        undoManager.beginUndoGrouping()
        await session.autoMaskWhiteBalance(id, actionName: "Auto")
        undoManager.endUndoGrouping()
        #expect(undoManager.undoActionName == "Auto")
        #expect(try #require(session.mask(id)).adjustments.color.temperature < 0)
        undoManager.undo()
        #expect(try #require(session.mask(id)).adjustments.isNeutral)
    }

    @Test func changingToolEndsThePipette() throws {
        let (session, _) = try makeSession()
        session.isPickingWhiteBalance = true
        session.selectedTool = .masks
        #expect(session.isPickingWhiteBalance, "re-selecting the same tool keeps it")
        session.selectedTool = .light
        #expect(!session.isPickingWhiteBalance)
    }
}

import EditModel
import Foundation
import Testing

@testable import EditorUI

@MainActor
struct MaskRenameTests {
    private func makeSession() throws -> (EditorSession, UUID) {
        let session = EditorSession(url: URL(fileURLWithPath: "/nonexistent/test.jpg"))
        session.selectedTool = .masks
        session.addMask(.radialGradient, actionName: "Add")
        let id = try #require(session.recipe.masks.first?.id)
        return (session, id)
    }

    @Test func renameSetsTrimmedNameAndEndsEditing() throws {
        let (session, id) = try makeSession()
        session.beginRenamingMask(id)
        #expect(session.isEditingText)
        session.renameMask(id, to: "  Sky  ", actionName: "Rename")
        #expect(session.mask(id)?.name == "Sky")
        #expect(!session.isEditingText)
    }

    @Test func emptyNameKeepsTheOldOne() throws {
        let (session, id) = try makeSession()
        let old = try #require(session.mask(id)?.name)
        session.beginRenamingMask(id)
        session.renameMask(id, to: "   ", actionName: "Rename")
        #expect(session.mask(id)?.name == old)
        #expect(!session.isEditingText)
    }

    @Test func cancelKeepsNameAndEndsEditing() throws {
        let (session, id) = try makeSession()
        let old = try #require(session.mask(id)?.name)
        session.beginRenamingMask(id)
        session.cancelRenamingMask()
        #expect(session.mask(id)?.name == old)
        #expect(!session.isEditingText)
    }

    @Test func renameIsOneUndoStep() throws {
        let (session, id) = try makeSession()
        let undoManager = UndoManager()
        undoManager.groupsByEvent = false
        session.undoManager = undoManager
        let old = try #require(session.mask(id)?.name)

        undoManager.beginUndoGrouping()
        session.renameMask(id, to: "Face", actionName: "Rename Mask")
        undoManager.endUndoGrouping()
        #expect(undoManager.undoActionName == "Rename Mask")
        undoManager.undo()
        #expect(session.mask(id)?.name == old)
    }

    /// Renaming to the same name records no undo step.
    @Test func unchangedNameRecordsNothing() throws {
        let (session, id) = try makeSession()
        let undoManager = UndoManager()
        session.undoManager = undoManager
        let old = try #require(session.mask(id)?.name)
        session.renameMask(id, to: old, actionName: "Rename Mask")
        #expect(!undoManager.canUndo)
    }

    /// Ending the field of a mask must not end editing another mask that was started meanwhile
    /// (double-click on a second mask while the first field is open).
    @Test func endingOldFieldKeepsNewOneOpen() throws {
        let (session, first) = try makeSession()
        session.addMask(.linearGradient, actionName: "Add")
        let second = try #require(session.recipe.masks.last?.id)
        session.beginRenamingMask(first)
        session.beginRenamingMask(second)
        session.renameMask(first, to: "Old field", actionName: "Rename")
        #expect(session.maskEditing.renamingMaskID == second)
        #expect(session.isEditingText)
    }

    @Test func unknownMaskCannotBeRenamed() throws {
        let (session, _) = try makeSession()
        session.beginRenamingMask(UUID())
        #expect(!session.isEditingText)
    }

    @Test func newObjectMaskStartsWithItsNameField() throws {
        let session = EditorSession(url: URL(fileURLWithPath: "/nonexistent/test.jpg"))
        session.selectedTool = .masks
        session.addMask(.object, actionName: "Add")
        let id = try #require(session.maskEditing.selectedMaskID)
        #expect(session.maskEditing.renamingMaskID == id)
        session.renameMask(id, to: "Vase", actionName: "Rename")
        #expect(session.mask(id)?.name == "Vase")
        #expect(!session.isEditingText)
    }

    @Test func otherNewMasksDoNotOpenTheNameField() throws {
        let (session, _) = try makeSession()
        #expect(session.maskEditing.renamingMaskID == nil)
    }
}

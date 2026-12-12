import EditModel
import Foundation
import Testing

@testable import EditorUI

/// Edit versions in the editor (EditorSession+Versions).
@MainActor
struct VersionSessionTests {
    private func makeSession() -> EditorSession {
        var recipe = EditRecipe()
        recipe[.exposure] = 1
        return EditorSession(url: URL(fileURLWithPath: "/nonexistent/test.jpg"), recipe: recipe)
    }

    @Test func newVersionCopiesTheEditAndSwitchingBringsItBack() {
        let session = makeSession()
        let first = session.activeVersionID
        session.addVersion(fromOriginal: false)
        #expect(session.recipe[.exposure] == 1)
        session.setValue(-2, for: .exposure)
        session.selectVersion(first)
        #expect(session.recipe[.exposure] == 1)
        let second = session.currentVersions.versions[1]
        #expect(second.recipe[.exposure] == -2, "the edit of the other version was kept")
    }

    @Test func newVersionFromOriginalIsUnedited() {
        let session = makeSession()
        session.addVersion(fromOriginal: true)
        #expect(session.recipe == EditRecipe())
        #expect(session.versionSet.versions.count == 2)
    }

    @Test func switchingStartsAFreshUndoHistoryAndSaves() {
        let session = makeSession()
        let undoManager = UndoManager()
        undoManager.groupsByEvent = false
        session.undoManager = undoManager
        var saves = 0
        session.onRecipeChange = { _ in saves += 1 }
        undoManager.beginUndoGrouping()
        session.reset(.light, actionName: "Reset")
        undoManager.endUndoGrouping()
        #expect(undoManager.canUndo)
        session.addVersion(fromOriginal: false)
        #expect(!undoManager.canUndo, "an undo must not change a version that isn't shown")
        #expect(saves > 1)
    }

    @Test func deletingTheActiveVersionEditsTheOther() {
        let session = makeSession()
        let first = session.activeVersionID
        session.addVersion(fromOriginal: true)
        session.deleteVersion(session.activeVersionID)
        #expect(session.activeVersionID == first)
        #expect(session.recipe[.exposure] == 1)
        session.deleteVersion(first)
        #expect(session.versionSet.versions.count == 1, "the last version stays")
    }

    @Test func renamingTurnsOffSingleKeyShortcuts() {
        let session = makeSession()
        session.renamingVersionID = session.activeVersionID
        #expect(session.isEditingText)
        session.renameVersion(session.activeVersionID, to: "Warm")
        #expect(session.versionSet.active.name == "Warm")
    }
}

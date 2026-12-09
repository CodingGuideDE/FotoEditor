import EditModel
import Foundation
import Testing

@testable import EditorUI

@MainActor
struct CropSessionTests {
    private func makeSession() -> EditorSession {
        EditorSession(url: URL(fileURLWithPath: "/nonexistent/test.jpg"))
    }

    private let smallCrop = NormalizedRect(x: 0.1, y: 0.1, width: 0.5, height: 0.5)

    @Test func cropToolShowsUncroppedImageOtherToolsShowCrop() {
        let session = makeSession()
        session.selectedTool = .crop
        #expect(session.isCropping)
        session.selectedTool = .light
        #expect(!session.isCropping)
    }

    @Test func cancelRestoresCropFromToolEntryAndReturnsToPreviousTool() {
        let session = makeSession()
        session.selectedTool = .color
        session.selectedTool = .crop
        session.setCrop(smallCrop)

        #expect(session.cancelCrop())
        #expect(session.crop == .full)
        #expect(session.selectedTool == .color)
    }

    @Test func applyKeepsCropAndReturnsToPreviousTool() {
        let session = makeSession()
        session.selectedTool = .crop
        session.setCrop(smallCrop)
        session.applyCrop()
        #expect(session.crop == smallCrop)
        #expect(session.selectedTool == .light)

        // Entering again and cancelling restores the applied crop, not the original.
        session.selectedTool = .crop
        session.setCrop(.full)
        session.cancelCrop()
        #expect(session.crop == smallCrop)
    }

    @Test func cancelOutsideCropToolDoesNothing() {
        let session = makeSession()
        #expect(!session.cancelCrop())
        #expect(session.selectedTool == .light)
    }

    @Test func cancelIsUndoable() {
        let session = makeSession()
        let undoManager = UndoManager()
        undoManager.groupsByEvent = false
        session.undoManager = undoManager
        session.selectedTool = .crop
        session.setCrop(smallCrop)

        undoManager.beginUndoGrouping()
        session.cancelCrop()
        undoManager.endUndoGrouping()
        #expect(session.crop == .full)
        undoManager.undo()
        #expect(session.crop == smallCrop)
    }

    @Test func cropTabShowsModifiedDot() {
        let session = makeSession()
        #expect(!session.isModified(.crop))
        session.setCrop(smallCrop)
        #expect(session.isModified(.crop))
    }
}

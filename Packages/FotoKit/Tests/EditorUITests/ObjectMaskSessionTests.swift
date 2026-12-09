import CoreImage
import EditModel
import Foundation
import Masking
import Testing

@testable import EditorUI
@testable import MediaIO

/// Object masks in the editor: clicks start, refine and remove areas; results reach the canvas.
@MainActor
struct ObjectMaskSessionTests {
    private func makeSession() -> EditorSession {
        let session = EditorSession(url: URL(fileURLWithPath: "/nonexistent/test.jpg"))
        let image = CIImage(color: CIColor(red: 0.4, green: 0.5, blue: 0.6))
            .cropped(to: CGRect(x: 0, y: 0, width: 300, height: 200))
        session.source = DecodedImage(
            image: image, isRAW: false, originalPixelSize: image.extent.size, contentType: .jpeg)
        session.updateCanvasMetrics(size: CGSize(width: 600, height: 400), displayScale: 2)
        session.selectedTool = .masks
        return session
    }

    private let a = NormalizedPoint(x: 0.2, y: 0.3)
    private let b = NormalizedPoint(x: 0.6, y: 0.4)
    private let c = NormalizedPoint(x: 0.8, y: 0.7)

    @Test func clicksStartAndRefineTheObject() throws {
        let session = makeSession()
        session.addMask(.object, actionName: "Add")
        let id = try #require(session.maskEditing.selectedMaskID)
        #expect(session.objectMask(of: id) == ObjectMask())

        // The first click always starts the object, even in "remove" mode.
        session.addObjectClick(at: a, to: id, excluding: true, actionName: "Click")
        session.addObjectClick(at: b, to: id, excluding: false, actionName: "Click")
        session.addObjectClick(at: c, to: id, excluding: true, actionName: "Click")
        let object = try #require(session.objectMask(of: id))
        #expect(object.prompts == [.init(point: a), .init(point: b), .init(point: c, isExcluded: true)])

        session.removeObjectClick(at: 1, of: id, actionName: "Remove")
        #expect(session.objectMask(of: id)?.prompts == [.init(point: a), .init(point: c, isExcluded: true)])

        session.clearObjectClicks(of: id, actionName: "Start Over")
        #expect(session.objectMask(of: id)?.prompts.isEmpty == true)
    }

    @Test func everyClickIsOneUndoStep() throws {
        let session = makeSession()
        let undoManager = UndoManager()
        undoManager.groupsByEvent = false
        session.undoManager = undoManager
        undoManager.beginUndoGrouping()
        session.addMask(.object, actionName: "Add")
        undoManager.endUndoGrouping()
        let id = try #require(session.maskEditing.selectedMaskID)
        undoManager.beginUndoGrouping()
        session.addObjectClick(at: a, to: id, excluding: false, actionName: "Click")
        undoManager.endUndoGrouping()
        undoManager.beginUndoGrouping()
        session.addObjectClick(at: b, to: id, excluding: false, actionName: "Click")
        undoManager.endUndoGrouping()
        undoManager.undo()
        #expect(session.objectMask(of: id)?.prompts == [.init(point: a)])
    }

    @Test func computedMaskRebuildsTheCanvas() throws {
        let session = makeSession()
        session.addMask(.object, actionName: "Add")
        let id = try #require(session.maskEditing.selectedMaskID)
        session.addObjectClick(at: a, to: id, excluding: false, actionName: "Click")
        let object = try #require(session.objectMask(of: id))
        #expect(!session.isObjectMaskReady(object))
        let before = try #require(session.displayImage)

        // What the asynchronous computation does when it finishes.
        let plane = Data(repeating: 255, count: 200)
        session.pipeline.maskRenderer.setObjectMask(
            SubjectSegmentation.Objects(width: 20, height: 10, planes: [plane]), for: object)
        session.maskEditing.runningObjectMasks = []
        session.maskEditing.segmentationRevision += 1

        #expect(session.isObjectMaskReady(object))
        #expect(session.displayImage !== before)
    }

    /// Dragging the feather is one undo step and keeps the computed mask: Vision does not run again.
    @Test func featherIsUndoableAndKeepsTheComputedMask() throws {
        let session = makeSession()
        session.addMask(.object, actionName: "Add")
        let id = try #require(session.maskEditing.selectedMaskID)
        session.addObjectClick(at: a, to: id, excluding: false, actionName: "Click")
        let object = try #require(session.objectMask(of: id))
        // Attached only now, so the feather is the only undo step.
        let undoManager = UndoManager()
        undoManager.groupsByEvent = false
        session.undoManager = undoManager
        session.pipeline.maskRenderer.setObjectMask(
            SubjectSegmentation.Objects(width: 20, height: 10, planes: [Data(repeating: 255, count: 200)]),
            for: object)

        undoManager.beginUndoGrouping()
        session.beginInteraction()
        for value in [10.0, 40, 70] {
            session.updateShape(of: id) { kind in
                guard case .object(var object) = kind else { return }
                object.feather = value
                kind = .object(object)
            }
        }
        session.endInteraction(actionName: "Change Feather")
        undoManager.endUndoGrouping()

        let soft = try #require(session.objectMask(of: id))
        #expect(soft.feather == 70)
        #expect(session.isObjectMaskReady(soft))
        #expect(session.pipeline.maskRenderer.missingObjectMasks(for: session.recipe).isEmpty)

        undoManager.undo()
        #expect(session.objectMask(of: id)?.feather == ObjectMask.defaultFeather)
        #expect(session.objectMask(of: id)?.prompts == object.prompts)
    }
}

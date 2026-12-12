import CoreImage
import EditModel
import Foundation
import Masking
import Testing

@testable import EditorUI
@testable import MediaIO

/// Subject, person and background masks in the editor: detection results and the hovered object
/// must reach the canvas, and clicks must change the selection.
@MainActor
struct SubjectMaskSessionTests {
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

    /// Two people: 0 = left half, 1 = top-right quarter (20 × 10 raster).
    private static func twoPeople() -> SubjectSegmentation.Objects {
        var left = Data(count: 200)
        var topRight = Data(count: 200)
        for y in 0..<10 {
            for x in 0..<20 {
                if x < 10 { left[y * 20 + x] = 255 }
                if x >= 10, y < 5 { topRight[y * 20 + x] = 255 }
            }
        }
        return SubjectSegmentation.Objects(width: 20, height: 10, planes: [left, topRight])
    }

    /// What the asynchronous detection does when it finishes.
    private func finishDetection(_ session: EditorSession) {
        session.pipeline.maskRenderer.setSegmentation(SubjectSegmentation([.people: Self.twoPeople()]))
        session.maskEditing.runningDetections = []
        session.maskEditing.segmentationRevision += 1
    }

    @Test func finishedDetectionRebuildsTheCanvas() throws {
        let session = makeSession()
        session.addMask(.person, actionName: "Add")
        #expect(session.maskEditing.isOverlayVisible)  // a detected mask shows its area right away
        let before = try #require(session.displayImage)
        #expect(session.displayImage === before)
        finishDetection(session)
        #expect(session.displayImage !== before)
    }

    @Test func hoveringAnotherObjectRebuildsTheCanvas() throws {
        let session = makeSession()
        session.addMask(.person, actionName: "Add")
        finishDetection(session)
        let plain = try #require(session.displayImage)

        session.hoverObject(at: NormalizedPoint(x: 0.25, y: 0.5), target: .person)
        #expect(session.maskEditing.hoveredObject?.index == 0)
        let hovered = try #require(session.displayImage)
        #expect(hovered !== plain)
        // Moving within the same object keeps the image.
        session.hoverObject(at: NormalizedPoint(x: 0.3, y: 0.6), target: .person)
        #expect(session.displayImage === hovered)
        session.hoverObject(at: nil, target: .person)
        #expect(session.maskEditing.hoveredObject == nil)
    }

    @Test func clicksSelectAddAndRemovePeople() throws {
        let session = makeSession()
        session.addMask(.person, actionName: "Add")
        finishDetection(session)
        let id = try #require(session.maskEditing.selectedMaskID)
        let people = try #require(session.detectedObjects(.people))

        session.pickObject(at: NormalizedPoint(x: 0.75, y: 0.25), in: id, extending: false, actionName: "Pick")
        var subject = try #require(session.subjectMask(of: id))
        #expect(people.objects(selectedBy: subject.points) == IndexSet([1]))

        session.pickObject(at: NormalizedPoint(x: 0.25, y: 0.5), in: id, extending: true, actionName: "Pick")
        subject = try #require(session.subjectMask(of: id))
        #expect(people.objects(selectedBy: subject.points) == IndexSet([0, 1]))

        session.pickObject(at: NormalizedPoint(x: 0.75, y: 0.25), in: id, extending: true, actionName: "Pick")
        subject = try #require(session.subjectMask(of: id))
        #expect(people.objects(selectedBy: subject.points) == IndexSet([0]))

        // ⇧-click on a person while all are selected removes just that one.
        session.selectAllObjects(in: id, actionName: "All")
        session.pickObject(at: NormalizedPoint(x: 0.25, y: 0.5), in: id, extending: true, actionName: "Pick")
        subject = try #require(session.subjectMask(of: id))
        #expect(people.objects(selectedBy: subject.points) == IndexSet([1]))

        // A click next to every person changes nothing.
        session.pickObject(at: NormalizedPoint(x: 0.75, y: 0.75), in: id, extending: false, actionName: "Pick")
        #expect(session.subjectMask(of: id) == subject)
    }

    /// Opening the mask tool starts subject detection, so a subject mask added later needs no
    /// further Vision run; a second prewarm while it runs starts nothing new.
    @Test func prewarmDetectsSubjectsBeforeTheMaskIsAdded() async throws {
        let session = makeSession()
        session.prewarmMaskDetection()
        #expect(session.maskEditing.runningDetections == [.subjects])
        session.prewarmMaskDetection()
        #expect(session.maskEditing.runningDetections == [.subjects])
        while !session.maskEditing.runningDetections.isEmpty {
            try await Task.sleep(for: .milliseconds(5))
        }
        #expect(session.pipeline.maskRenderer.segmentation?.detections.contains(.subjects) == true)
        session.addMask(.subject, actionName: "Add")
        #expect(session.pipeline.maskRenderer.missingDetections(for: session.recipe).isEmpty)
    }
}

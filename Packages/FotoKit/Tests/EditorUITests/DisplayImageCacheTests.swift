import CoreImage
import EditModel
import Foundation
import Testing

@testable import EditorUI
@testable import MediaIO

/// Zoom and pan must not rebuild the render graph, or every zoom frame runs the whole pipeline.
@MainActor
struct DisplayImageCacheTests {
    private func makeSession() -> EditorSession {
        let session = EditorSession(url: URL(fileURLWithPath: "/nonexistent/test.jpg"))
        let image = CIImage(color: CIColor(red: 0.4, green: 0.5, blue: 0.6))
            .cropped(to: CGRect(x: 0, y: 0, width: 300, height: 200))
        session.source = DecodedImage(
            image: image, isRAW: false, originalPixelSize: image.extent.size, contentType: .jpeg)
        session.updateCanvasMetrics(size: CGSize(width: 600, height: 400), displayScale: 2)
        return session
    }

    @Test func zoomAndPanKeepTheSameImage() throws {
        let session = makeSession()
        let before = try #require(session.displayImage)
        session.zoom(by: 2, anchor: CGPoint(x: 100, y: 100))
        session.pan(by: CGSize(width: 20, height: -10))
        #expect(!session.viewport.isFit)
        #expect(session.displayImage === before)
    }

    @Test func editsToolsAndOriginalBuildANewImage() throws {
        let session = makeSession()
        let first = try #require(session.displayImage)

        session.setValue(30, for: .exposure)
        let edited = try #require(session.displayImage)
        #expect(edited !== first)
        #expect(session.displayImage === edited)

        session.selectedTool = .crop
        #expect(session.displayImage !== edited)

        session.selectedTool = .light
        session.isShowingOriginal = true
        #expect(session.displayImage === session.source?.image)
    }
}

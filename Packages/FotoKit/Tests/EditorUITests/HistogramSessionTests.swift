import CoreImage
import EditModel
import Foundation
import RenderEngine
import Testing

@testable import EditorUI
@testable import MediaIO

@MainActor
struct HistogramSessionTests {
    private func makeSession() -> EditorSession {
        let session = EditorSession(url: URL(fileURLWithPath: "/nonexistent/test.jpg"))
        let image = CIImage(color: CIColor(red: 0.2, green: 0.2, blue: 0.2))
            .cropped(to: CGRect(x: 0, y: 0, width: 1200, height: 800))
        session.source = DecodedImage(
            image: image, isRAW: false, originalPixelSize: image.extent.size, contentType: .jpeg)
        return session
    }

    /// Waits until the running computation has published its result.
    private func settle(_ session: EditorSession) async {
        for _ in 0..<200 where session.histogramState.task != nil || session.histogramState.isStale {
            try? await Task.sleep(for: .milliseconds(10))
        }
    }

    @Test func histogramFollowsTheEdit() async throws {
        let session = makeSession()
        session.updateHistogram()
        await settle(session)
        let before = try #require(session.histogramState.histogram)
        #expect(abs(before.pixelCount - 512 * 341) <= 1024)  // ≤ 512 px on the long side
        #expect(!before.highlightsClipped)

        session.setValue(5, for: .exposure)
        session.updateHistogram()
        await settle(session)
        let after = try #require(session.histogramState.histogram)
        #expect(after.highlightsClipped)
    }

    @Test func changesDuringAComputationAreComputedAfterIt() async throws {
        let session = makeSession()
        session.updateHistogram()
        session.setValue(5, for: .exposure)
        session.updateHistogram()  // only marks the running computation stale
        #expect(session.histogramState.isStale)
        await settle(session)
        #expect(session.histogramState.histogram?.highlightsClipped == true)
    }

    @Test func clippingOverlayRebuildsTheCanvasImage() throws {
        let session = makeSession()
        let plain = try #require(session.displayImage)
        session.toggleClippingOverlay()
        let overlaid = try #require(session.displayImage)
        #expect(overlaid !== plain)
        session.toggleClippingOverlay()
        #expect(session.displayImage !== overlaid)
    }
}

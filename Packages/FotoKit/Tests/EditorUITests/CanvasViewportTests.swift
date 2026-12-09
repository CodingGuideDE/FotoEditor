import CoreGraphics
import Testing

@testable import EditorUI

struct CanvasViewportTests {
    /// 2:1 photo in a 400 × 400 view: fits at 400 × 200, centered vertically.
    private let content = CGSize(width: 2000, height: 1000)
    private let view = CGSize(width: 400, height: 400)

    private func close(_ a: CGRect, _ b: CGRect) -> Bool {
        abs(a.minX - b.minX) < 0.001 && abs(a.minY - b.minY) < 0.001 && abs(a.width - b.width) < 0.001
            && abs(a.height - b.height) < 0.001
    }

    @Test func fitIsAspectFitAndCentered() {
        let rect = CanvasViewport.fit.displayedRect(contentSize: content, viewSize: view)
        #expect(close(rect, CGRect(x: 0, y: 100, width: 400, height: 200)))
    }

    @Test func magnificationScalesAroundCenter() {
        let rect = CanvasViewport(magnification: 2).displayedRect(contentSize: content, viewSize: view)
        // 800 × 400, centered on the photo center: x from −200, y from 0.
        #expect(close(rect, CGRect(x: -200, y: 0, width: 800, height: 400)))
    }

    @Test func panIsClampedToThePhotoEdges() {
        let farLeft = CanvasViewport(magnification: 2, center: CGPoint(x: 0, y: 0))
        let rect = farLeft.displayedRect(contentSize: content, viewSize: view)
        // Left edge of the photo at the left edge of the view, no gap.
        #expect(abs(rect.minX) < 0.001)
        // Vertically the photo exactly fills the view at 2×, so it stays centered.
        #expect(abs(rect.minY) < 0.001)
    }

    @Test func magnificationNeverGoesBelowFit() {
        let rect = CanvasViewport(magnification: 0.5).displayedRect(contentSize: content, viewSize: view)
        #expect(close(rect, CGRect(x: 0, y: 100, width: 400, height: 200)))
    }

    @Test func zoomKeepsThePointUnderTheAnchor() {
        let anchor = CGPoint(x: 300, y: 150)
        let before = CanvasViewport.fit.displayedRect(contentSize: content, viewSize: view)
        let photoPoint = CGPoint(
            x: (anchor.x - before.minX) / before.width, y: (anchor.y - before.minY) / before.height)

        let zoomed = CanvasViewport.fit.zoomed(to: 3, anchor: anchor, contentSize: content, viewSize: view, maximum: 10)
        let after = zoomed.displayedRect(contentSize: content, viewSize: view)
        #expect(abs(after.minX + photoPoint.x * after.width - anchor.x) < 0.001)
        #expect(abs(after.minY + photoPoint.y * after.height - anchor.y) < 0.001)
        #expect(zoomed.magnification == 3)
    }

    @Test func zoomRespectsMaximum() {
        let zoomed = CanvasViewport.fit.zoomed(
            to: 50, anchor: CGPoint(x: 200, y: 200), contentSize: content, viewSize: view, maximum: 4)
        #expect(zoomed.magnification == 4)
    }

    @Test func panningMovesWithThePointer() {
        let start = CanvasViewport(magnification: 4)
        let before = start.displayedRect(contentSize: content, viewSize: view)
        let moved = start.panned(by: CGSize(width: 30, height: -20), contentSize: content, viewSize: view)
        let after = moved.displayedRect(contentSize: content, viewSize: view)
        #expect(abs(after.minX - before.minX - 30) < 0.001)
        #expect(abs(after.minY - before.minY + 20) < 0.001)
    }

    @Test func pixelZoomAndMagnificationAreInverse() {
        let original = CGSize(width: 4000, height: 2000)
        // Fit: 400 points for 4000 pixels at 2× display scale = 20 %.
        let fit = CanvasViewport.fitPixelZoom(originalSize: original, viewSize: view, displayScale: 2)
        #expect(abs(fit - 0.2) < 0.0001)
        let hundred = CanvasViewport.magnification(
            forPixelZoom: 1, originalSize: original, viewSize: view, displayScale: 2)
        #expect(abs(hundred - 5) < 0.0001)
        let viewport = CanvasViewport(magnification: hundred)
        #expect(abs(viewport.pixelZoom(originalSize: original, viewSize: view, displayScale: 2) - 1) < 0.0001)
    }

    @Test func smallPhotosDoNotZoomBelowFitFor100Percent() {
        // 100 × 50 photo is shown larger than 100 % already at fit.
        let magnification = CanvasViewport.magnification(
            forPixelZoom: 1, originalSize: CGSize(width: 100, height: 50), viewSize: view, displayScale: 2)
        #expect(magnification == 1)
    }
}

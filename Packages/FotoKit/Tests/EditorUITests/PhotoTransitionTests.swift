import CoreImage
import EditModel
import Foundation
import Testing

@testable import EditorUI
@testable import MediaIO

/// What the zoom between library and editor reads from the session (EditorSession+Transition).
@MainActor
struct PhotoTransitionTests {
    private func makeSession() throws -> EditorSession {
        let session = EditorSession(url: URL(fileURLWithPath: "/nonexistent/test.jpg"))
        let space = try #require(CGColorSpace(name: CGColorSpace.extendedLinearSRGB))
        let color = try #require(CIColor(red: 0.5, green: 0.4, blue: 0.3, alpha: 1, colorSpace: space))
        let image = CIImage(color: color).cropped(to: CGRect(x: 0, y: 0, width: 300, height: 200))
        session.source = DecodedImage(
            image: image, isRAW: false, originalPixelSize: image.extent.size, contentType: .jpeg)
        return session
    }

    @Test func photoFrameIsTheCanvasFitInWindowCoordinates() throws {
        let session = try makeSession()
        #expect(session.photoFrame == nil, "unknown until the canvas is laid out")
        session.updateCanvasFrame(CGRect(x: 10, y: 50, width: 600, height: 600))
        // 3:2 fitted into 600 × 600: full width, 400 high, centered vertically.
        #expect(session.photoFrame == CGRect(x: 10, y: 150, width: 600, height: 400))
    }

    @Test func noPhotoFrameWhileCroppingOrZoomed() throws {
        let session = try makeSession()
        session.updateCanvasFrame(CGRect(x: 0, y: 0, width: 600, height: 400))
        session.selectedTool = .crop
        #expect(session.photoFrame == nil)
        session.selectedTool = .light
        session.updateCanvasMetrics(size: CGSize(width: 600, height: 400), displayScale: 2)
        session.zoomIn()
        #expect(session.photoFrame == nil)
    }

    @Test func snapshotShowsTheEditAtTheRequestedSize() async throws {
        let session = try makeSession()
        let plain = try #require(await session.snapshot(maxPixelSize: 150))
        #expect(plain.width == 150)
        #expect(plain.height == 100)
        session.setValue(2, for: .exposure)
        let brighter = try #require(await session.snapshot(maxPixelSize: 150))
        #expect(Self.firstRed(brighter) > Self.firstRed(plain))
    }

    @Test func presentationIsReportedOnce() throws {
        let session = try makeSession()
        #expect(!session.hasPresentedPhoto)
        session.photoWasPresented()
        session.photoWasPresented()
        #expect(session.hasPresentedPhoto)
    }

    private static func firstRed(_ image: CGImage) -> UInt8 {
        var pixel = [UInt8](repeating: 0, count: 4)
        let context = CGContext(
            data: &pixel, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        context?.draw(image, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        return pixel[0]
    }
}

import CoreGraphics
import CoreImage
import Foundation
import Testing

@testable import RenderEngine

struct HistogramTests {
    private let context = RenderContext.shared.ciContext
    private let srgb = CGColorSpace(name: CGColorSpace.sRGB)!

    /// Solid patch with sRGB-encoded components.
    private func patch(_ r: Double, _ g: Double, _ b: Double, _ rect: CGRect) -> CIImage {
        CIImage(color: CIColor(red: r, green: g, blue: b, alpha: 1, colorSpace: srgb)!).cropped(to: rect)
    }

    @Test func countsChannelsInSRGBBins() throws {
        let image = patch(1, 0.5, 0, CGRect(x: 0, y: 0, width: 100, height: 50))
        let histogram = try #require(Histogram.compute(of: image, context: context))
        #expect(histogram.pixelCount == 5000)
        #expect(histogram.red[255] == 5000)
        #expect(histogram.green[127] + histogram.green[128] == 5000)
        #expect(histogram.blue[0] == 5000)
        // Rec. 709 luma of (255, 128, 0) = 0.2126 · 255 + 0.7152 · 128 ≈ 146.
        let luma = try #require(histogram.luminance.firstIndex { $0 > 0 })
        #expect(abs(luma - 146) <= 1)
    }

    @Test func largeImagesAreScaledDown() throws {
        let image = patch(0.5, 0.5, 0.5, CGRect(x: 10, y: 20, width: 2048, height: 1024))
        let histogram = try #require(Histogram.compute(of: image, context: context))
        #expect(histogram.pixelCount == 512 * 256)
    }

    @Test func clippingFollowsTheRule() throws {
        // A quarter white, a quarter pure red (a channel clipped), a quarter black, a quarter pure blue.
        let image = patch(1, 1, 1, CGRect(x: 0, y: 0, width: 50, height: 50))
            .composited(over: patch(1, 0, 0, CGRect(x: 50, y: 0, width: 50, height: 50)))
            .composited(over: patch(0, 0, 0, CGRect(x: 0, y: 50, width: 50, height: 50)))
            .composited(over: patch(0, 0, 1, CGRect(x: 50, y: 50, width: 50, height: 50)))
        let histogram = try #require(Histogram.compute(of: image, context: context))
        #expect(histogram.pixelCount == 10_000)
        // White, red and blue each have a channel at 255; only black is all zero.
        #expect(abs(histogram.highlightClippedFraction - 0.75) < 0.01)
        #expect(abs(histogram.shadowClippedFraction - 0.25) < 0.01)
        #expect(histogram.highlightsClipped && histogram.shadowsClipped)
    }

    @Test func midtonesAreNotClipped() throws {
        let histogram = try #require(
            Histogram.compute(of: patch(0.4, 0.5, 0.6, CGRect(x: 0, y: 0, width: 64, height: 64)), context: context))
        #expect(!histogram.highlightsClipped && !histogram.shadowsClipped)
    }

    @Test func transparentPixelsAreNotCounted() throws {
        let transparent = CIImage(color: .clear).cropped(to: CGRect(x: 0, y: 0, width: 100, height: 100))
        let image = patch(0.5, 0.5, 0.5, CGRect(x: 0, y: 0, width: 50, height: 100)).composited(over: transparent)
        let histogram = try #require(Histogram.compute(of: image, context: context))
        #expect(histogram.pixelCount == 5000)
        #expect(histogram.shadowClippedCount == 0)
    }

    // MARK: Canvas overlay

    private func pixel(_ image: CIImage) -> [Float] {
        var pixel = [Float](repeating: 0, count: 4)
        context.render(
            image, toBitmap: &pixel, rowBytes: 16, bounds: CGRect(x: 0, y: 0, width: 1, height: 1), format: .RGBAf,
            colorSpace: srgb)
        return pixel
    }

    @Test func overlayColorsClippedPixelsOnly() {
        let red = CGColor(srgbRed: 1, green: 0, blue: 0, alpha: 1)
        let blue = CGColor(srgbRed: 0, green: 0, blue: 1, alpha: 1)
        func overlaid(_ r: Double, _ g: Double, _ b: Double) -> [Float] {
            pixel(
                ClippingOverlay.apply(
                    to: patch(r, g, b, CGRect(x: 0, y: 0, width: 4, height: 4)), highlightColor: red,
                    shadowColor: blue))
        }
        let white = overlaid(1, 1, 1)
        #expect(white[0] > 0.99 && white[1] < 0.01 && white[2] < 0.01)
        let black = overlaid(0, 0, 0)
        #expect(black[0] < 0.01 && black[1] < 0.01 && black[2] > 0.99)
        let gray = overlaid(0.5, 0.5, 0.5)
        #expect(abs(gray[0] - 0.5) < 0.01 && abs(gray[2] - 0.5) < 0.01)
        // Just below white stays as it is.
        let bright = overlaid(0.98, 0.98, 0.98)
        #expect(abs(bright[0] - 0.98) < 0.01)
    }

    @Test func clippingKernelCompiles() {
        #expect(ClippingOverlay.kernel != nil)
    }
}

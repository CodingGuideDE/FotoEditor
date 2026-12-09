import CoreImage
import Foundation
import os

/// Tonal distribution of a rendered photo (ARCHITECTURE.md §4.5): 256 bins per channel of the
/// sRGB-encoded result, as in other editors, plus how many pixels are clipped.
///
/// Clipping uses the same rule as the canvas overlay (`ClippingOverlay`):
/// highlights = at least one channel at 255 (that channel lost its detail),
/// shadows = all channels at 0 (pure black).
// SPEC: "clipped" = any channel for highlights, all channels for shadows. Counting a single
// channel at 0 would flag every saturated color (a pure blue sky has red = 0) as shadow clipping.
public struct Histogram: Sendable, Equatable {
    public static let binCount = 256

    public var red: [Int]
    public var green: [Int]
    public var blue: [Int]
    /// Rec. 709 luma of the sRGB-encoded values.
    public var luminance: [Int]
    /// Pixels counted (transparent pixels, e.g. the corners of a straightened photo, are not).
    public var pixelCount: Int
    public var highlightClippedCount: Int
    public var shadowClippedCount: Int

    /// Share of clipped pixels from which the clipping indicators light up. A few single pixels
    /// (specular highlights, noise) don't count.
    public static let clippingIndicatorThreshold = 0.0005

    public var highlightClippedFraction: Double { fraction(highlightClippedCount) }
    public var shadowClippedFraction: Double { fraction(shadowClippedCount) }
    public var highlightsClipped: Bool { highlightClippedFraction >= Self.clippingIndicatorThreshold }
    public var shadowsClipped: Bool { shadowClippedFraction >= Self.clippingIndicatorThreshold }

    private func fraction(_ count: Int) -> Double {
        pixelCount > 0 ? Double(count) / Double(pixelCount) : 0
    }

    public init(
        red: [Int], green: [Int], blue: [Int], luminance: [Int], pixelCount: Int, highlightClippedCount: Int,
        shadowClippedCount: Int
    ) {
        self.red = red
        self.green = green
        self.blue = blue
        self.luminance = luminance
        self.pixelCount = pixelCount
        self.highlightClippedCount = highlightClippedCount
        self.shadowClippedCount = shadowClippedCount
    }

    /// Counts the pixels of an RGBA8 bitmap with premultiplied alpha.
    static func counting(rgba bytes: UnsafeRawBufferPointer, pixelCount count: Int) -> Histogram {
        var red = [Int](repeating: 0, count: binCount)
        var green = red
        var blue = red
        var luminance = red
        var counted = 0
        var highlights = 0
        var shadows = 0
        for index in 0..<count {
            let offset = index * 4
            let alpha = Int(bytes[offset + 3])
            guard alpha > 0 else { continue }
            func channel(_ value: UInt8) -> Int {
                alpha == 255 ? Int(value) : min((Int(value) * 255 + alpha / 2) / alpha, 255)
            }
            let r = channel(bytes[offset])
            let g = channel(bytes[offset + 1])
            let b = channel(bytes[offset + 2])
            red[r] += 1
            green[g] += 1
            blue[b] += 1
            // Rec. 709 weights in fixed point (sum 65536).
            luminance[min((13933 * r + 46871 * g + 4732 * b + 32768) >> 16, 255)] += 1
            counted += 1
            if max(r, g, b) == 255 { highlights += 1 }
            if max(r, g, b) == 0 { shadows += 1 }
        }
        return Histogram(
            red: red, green: green, blue: blue, luminance: luminance, pixelCount: counted,
            highlightClippedCount: highlights, shadowClippedCount: shadows)
    }
}

extension Histogram {
    /// Longest side of the image the histogram is counted on.
    public static let maximumSide: CGFloat = 512

    private static let logger = Logger(subsystem: "com.fotoeditor.app", category: "RenderEngine")
    private static let signposter = OSSignposter(logger: logger)

    /// Renders `image` scaled to at most `maximumSide` and counts it. Blocking GPU work plus a
    /// short CPU pass: never call it on the main actor.
    public static func compute(of image: CIImage, context: CIContext) -> Histogram? {
        let state = signposter.beginInterval("histogram")
        defer { signposter.endInterval("histogram", state) }

        let extent = image.extent
        guard !extent.isInfinite, extent.width >= 1, extent.height >= 1 else { return nil }
        let scale = min(1, maximumSide / max(extent.width, extent.height))
        // Linear sampling only: a Lanczos filter overshoots at edges and would report clipping
        // that isn't in the photo.
        let scaled = image.transformed(by: CGAffineTransform(translationX: -extent.minX, y: -extent.minY))
            .transformed(by: CGAffineTransform(scaleX: scale, y: scale))
            .samplingLinear()
        let width = max(Int((extent.width * scale).rounded(.down)), 1)
        let height = max(Int((extent.height * scale).rounded(.down)), 1)
        guard let space = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }

        var bitmap = [UInt8](repeating: 0, count: width * height * 4)
        bitmap.withUnsafeMutableBytes { bytes in
            context.render(
                scaled, toBitmap: bytes.baseAddress!, rowBytes: width * 4,
                bounds: CGRect(x: 0, y: 0, width: width, height: height), format: .RGBA8, colorSpace: space)
        }
        return bitmap.withUnsafeBytes { counting(rgba: $0, pixelCount: width * height) }
    }
}

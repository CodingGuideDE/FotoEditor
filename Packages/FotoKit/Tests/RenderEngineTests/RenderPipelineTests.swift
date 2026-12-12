import CoreImage
import EditModel
import Foundation
import Testing

@testable import RenderEngine

struct RenderPipelineTests {
    private let space = RenderContext.workingColorSpace
    private let pipeline = RenderPipeline()

    /// Solid linear color patch.
    private func patch(_ r: Double, _ g: Double, _ b: Double) throws -> CIImage {
        let color = try #require(CIColor(red: r, green: g, blue: b, alpha: 1, colorSpace: space))
        return CIImage(color: color).cropped(to: CGRect(x: 0, y: 0, width: 4, height: 4))
    }

    /// Renders the center pixel as linear RGB floats.
    private func pixel(_ image: CIImage) -> SIMD3<Float> {
        var values = [Float](repeating: 0, count: 4)
        RenderContext.shared.ciContext.render(
            image, toBitmap: &values, rowBytes: 16, bounds: CGRect(x: 1, y: 1, width: 1, height: 1),
            format: .RGBAf, colorSpace: space)
        return SIMD3(values[0], values[1], values[2])
    }

    private func render(_ recipe: EditRecipe, _ r: Double, _ g: Double, _ b: Double) throws -> SIMD3<Float> {
        pixel(pipeline.apply(recipe, to: try patch(r, g, b)))
    }

    @Test func kernelsCompile() {
        #expect(KernelLibrary.availableKernelNames.isSuperset(of: ["fotoTone", "fotoColor"]))
        #expect(ToneKernel.kernel != nil)
        #expect(ColorKernel.kernel != nil)
    }

    @Test func neutralRecipeIsIdentity() throws {
        let out = try render(EditRecipe(), 0.18, 0.4, 0.7)
        #expect(abs(out.x - 0.18) < 0.002)
        #expect(abs(out.y - 0.4) < 0.002)
        #expect(abs(out.z - 0.7) < 0.002)
    }

    @Test func exposurePlusOneDoublesLinearValues() throws {
        var recipe = EditRecipe()
        recipe[.exposure] = 1
        let out = try render(recipe, 0.1, 0.2, 0.3)
        #expect(abs(out.x - 0.2) < 0.003)
        #expect(abs(out.z - 0.6) < 0.003)
    }

    @Test func toneKernelWithZeroParametersIsIdentity() throws {
        let tone = ParameterMapping.Tone(exposureEV: 0, contrast: 0, highlights: 0, shadows: 0, whites: 0, blacks: 0)
        let out = pixel(ToneKernel.apply(tone, to: try patch(0.18, 0.4, 0.7)))
        #expect(abs(out.x - 0.18) < 0.002)
        #expect(abs(out.z - 0.7) < 0.002)
    }

    @Test func shadowsLiftDarkTones() throws {
        var recipe = EditRecipe()
        recipe[.shadows] = 100
        let out = try render(recipe, 0.05, 0.05, 0.05)
        #expect(out.x > 0.06)
        // Pure black stays black.
        #expect(try render(recipe, 0, 0, 0).x < 0.001)
    }

    @Test func highlightsDarkenBrightTones() throws {
        var recipe = EditRecipe()
        recipe[.highlights] = -100
        #expect(try render(recipe, 0.5, 0.5, 0.5).x < 0.49)
    }

    @Test func contrastSpreadsTones() throws {
        var recipe = EditRecipe()
        recipe[.contrast] = 100
        #expect(try render(recipe, 0.05, 0.05, 0.05).x < 0.05)
        #expect(try render(recipe, 0.6, 0.6, 0.6).x > 0.6)
    }

    @Test(arguments: [-100.0, 100.0])
    func contrastKeepsMiddleGreyBlackAndWhite(amount: Double) throws {
        var recipe = EditRecipe()
        recipe[.contrast] = amount
        #expect(abs(try render(recipe, 0.18, 0.18, 0.18).x - 0.18) < 0.002)
        #expect(try render(recipe, 0, 0, 0).x < 0.001)
        #expect(abs(try render(recipe, 1, 1, 1).x - 1) < 0.002)
    }

    @Test(arguments: [-100.0, 100.0])
    func contrastDoesNotChangeBrightnessOfSaturatedColors(amount: Double) throws {
        var recipe = EditRecipe()
        recipe[.contrast] = amount
        for color in [SIMD3<Double>(0.8, 0.05, 0.03), SIMD3(0.05, 0.2, 0.75)] {
            let before = Self.oklabLightness(SIMD3<Float>(color))
            let after = Self.oklabLightness(try render(recipe, color.x, color.y, color.z))
            #expect(abs(after - before) < 0.04, "\(color)")
        }
    }

    /// Each tone slider acts on its own range only: tones in `untouched` keep their value
    /// (within a few percent), tones in `affected` change in the slider's direction.
    @Test(arguments: [
        (ParameterID.shadows, [0.6, 1.0], 0.04),
        (ParameterID.highlights, [0.0, 0.02, 0.18], 0.6),
        (ParameterID.blacks, [0.6, 1.0], 0.02),
    ])
    func toneSlidersStayInTheirRange(parameter: ParameterID, untouched: [Double], affected: Double) throws {
        for amount in [-100.0, 100.0] {
            var recipe = EditRecipe()
            recipe[parameter] = amount
            for grey in untouched {
                let out = Double(try render(recipe, grey, grey, grey).x)
                #expect(abs(out - grey) <= max(0.002, grey * 0.01), "\(parameter) \(amount) @ \(grey)")
            }
            let out = Double(try render(recipe, affected, affected, affected).x)
            #expect(amount > 0 ? out > affected * 1.15 : out < affected * 0.85, "\(parameter) \(amount)")
            // Middle grey moves at most slightly.
            #expect(abs(Double(try render(recipe, 0.18, 0.18, 0.18).x) - 0.18) < 0.18 * 0.07, "\(parameter) \(amount)")
        }
    }

    @Test(arguments: [-100.0, 100.0])
    func whitesMoveTheWhitePointNotTheMidtones(amount: Double) throws {
        var recipe = EditRecipe()
        recipe[.whites] = amount
        let bright = try render(recipe, 0.8, 0.8, 0.8).x
        #expect(amount > 0 ? bright > 0.95 : bright < 0.7)
        #expect(abs(try render(recipe, 0.18, 0.18, 0.18).x - 0.18) < 0.18 * 0.07)
        #expect(abs(try render(recipe, 0.01, 0.01, 0.01).x - 0.01) < 0.001)
    }

    /// No slider may create tonal inversions (a darker input becoming brighter than a brighter one).
    @Test(arguments: [ParameterID.contrast, .highlights, .shadows, .whites, .blacks])
    func toneCurveIsMonotonic(parameter: ParameterID) throws {
        let count = 256
        var ramp = [Float](repeating: 1, count: count * 4)
        for i in 0..<count {
            let value = pow(Float(i) / Float(count - 1), 2.2)
            ramp[i * 4] = value
            ramp[i * 4 + 1] = value
            ramp[i * 4 + 2] = value
        }
        let image = CIImage(
            bitmapData: ramp.withUnsafeBytes { Data($0) }, bytesPerRow: count * 16,
            size: CGSize(width: count, height: 1), format: .RGBAf, colorSpace: space)
        for amount in [-100.0, 100.0] {
            var recipe = EditRecipe()
            recipe[parameter] = amount
            var out = [Float](repeating: 0, count: count * 4)
            RenderContext.shared.ciContext.render(
                pipeline.apply(recipe, to: image), toBitmap: &out, rowBytes: count * 16,
                bounds: CGRect(x: 0, y: 0, width: count, height: 1), format: .RGBAf, colorSpace: space)
            for i in 1..<count {
                #expect(out[i * 4] >= out[(i - 1) * 4] - 1e-4, "\(parameter) \(amount) at \(i)")
            }
        }
    }

    @Test func toneNeverPushesSaturatedChannelsPastWhite() throws {
        for (parameter, amount) in [
            (ParameterID.shadows, 100.0), (.highlights, 100.0), (.contrast, 100.0), (.contrast, -100.0),
        ] {
            var recipe = EditRecipe()
            recipe[parameter] = amount
            for color in [SIMD3<Double>(0, 0, 0.5), SIMD3(0.9, 0.1, 0.05), SIMD3(0.1, 0.3, 0.95)] {
                let out = try render(recipe, color.x, color.y, color.z)
                #expect(out.max() <= 1.001, "\(parameter) \(amount) \(color) → \(out)")
                #expect(out.min() >= -0.001, "\(parameter) \(amount) \(color) → \(out)")
            }
        }
    }

    @Test(arguments: [ParameterID.shadows, .highlights, .contrast, .whites, .blacks])
    func tonePreservesHue(parameter: ParameterID) throws {
        var recipe = EditRecipe()
        recipe[parameter] = 80
        for color in [SIMD3<Double>(0.1, 0.05, 0.02), SIMD3(0.5, 0.35, 0.2), SIMD3(0.05, 0.2, 0.75)] {
            let before = Self.oklabHue(SIMD3<Float>(color))
            let after = Self.oklabHue(try render(recipe, color.x, color.y, color.z))
            #expect(abs(after - before) < 0.06, "\(parameter) \(color)")  // ≈ 3.5°
        }
    }

    @Test func positiveTemperatureWarms() throws {
        var recipe = EditRecipe()
        recipe[.temperature] = 50
        let out = try render(recipe, 0.3, 0.3, 0.3)
        #expect(out.x > out.z)
    }

    @Test func positiveTintAddsMagenta() throws {
        var recipe = EditRecipe()
        recipe[.tint] = 50
        let out = try render(recipe, 0.3, 0.3, 0.3)
        #expect(out.y < out.x && out.y < out.z)
    }

    // MARK: Geometry

    /// 100×50 image: left half red, right half blue (Core Image origin bottom-left).
    private func splitImage() throws -> CIImage {
        let red = try #require(CIColor(red: 1, green: 0, blue: 0, alpha: 1, colorSpace: space))
        let blue = try #require(CIColor(red: 0, green: 0, blue: 1, alpha: 1, colorSpace: space))
        let left = CIImage(color: red).cropped(to: CGRect(x: 0, y: 0, width: 50, height: 50))
        let right = CIImage(color: blue).cropped(to: CGRect(x: 50, y: 0, width: 50, height: 50))
        return right.composited(over: left)
    }

    @Test func cropKeepsSelectedRegionAndMovesItToOrigin() throws {
        var recipe = EditRecipe()
        // Right 40 % of the width, top half (top-left origin in the recipe).
        recipe.geometry.crop = NormalizedRect(x: 0.6, y: 0, width: 0.4, height: 0.5)
        let output = pipeline.apply(recipe, to: try splitImage())
        #expect(output.extent == CGRect(x: 0, y: 0, width: 40, height: 25))
        let out = pixel(output)
        #expect(out.z > 0.99 && out.x < 0.01)  // only blue remains
    }

    @Test func cropUsesTopLeftOrigin() throws {
        // A red-over-blue image: top half red in screen terms = high y in Core Image.
        let red = try #require(CIColor(red: 1, green: 0, blue: 0, alpha: 1, colorSpace: space))
        let blue = try #require(CIColor(red: 0, green: 0, blue: 1, alpha: 1, colorSpace: space))
        let top = CIImage(color: red).cropped(to: CGRect(x: 0, y: 25, width: 50, height: 25))
        let bottom = CIImage(color: blue).cropped(to: CGRect(x: 0, y: 0, width: 50, height: 25))
        var recipe = EditRecipe()
        recipe.geometry.crop = NormalizedRect(x: 0, y: 0, width: 1, height: 0.4)
        let out = pixel(pipeline.apply(recipe, to: top.composited(over: bottom)))
        #expect(out.x > 0.99 && out.z < 0.01)
    }

    @Test func cropSnapsToWholePixels() throws {
        var recipe = EditRecipe()
        recipe.geometry.crop = NormalizedRect(x: 0.123, y: 0.0, width: 0.333, height: 0.777)
        let extent = pipeline.apply(recipe, to: try splitImage()).extent
        #expect(extent.origin == .zero)
        #expect(extent.width == extent.width.rounded() && extent.height == extent.height.rounded())
    }

    /// The canvas zooms onto `cropRect`; it must be exactly the region the geometry stage keeps.
    @Test func cropRectMatchesRenderedCrop() throws {
        let source = try splitImage()
        var recipe = EditRecipe()
        recipe.geometry.crop = NormalizedRect(x: 0.123, y: 0.2, width: 0.333, height: 0.777)
        let rect = try #require(RenderPipeline.cropRect(for: recipe.geometry.crop, in: source.extent))
        #expect(rect.size == pipeline.apply(recipe, to: source).extent.size)
        #expect(rect == CGRect(x: 12, y: 1, width: 34, height: 39))
        #expect(RenderPipeline.cropRect(for: .full, in: .infinite) == nil)
    }

    @Test func cropCanBeSkippedForTheCropTool() throws {
        var recipe = EditRecipe()
        recipe.geometry.crop = NormalizedRect(x: 0.6, y: 0, width: 0.4, height: 0.5)
        recipe[.exposure] = 1
        let source = try splitImage()
        let output = pipeline.apply(recipe, to: source, includeCrop: false)
        #expect(output.extent == source.extent)
    }

    @Test func whiteBalanceKeepsBrightness() throws {
        for (parameter, amount) in [
            (ParameterID.temperature, -100.0), (.temperature, 100.0), (.tint, -100.0), (.tint, 100.0),
        ] {
            var recipe = EditRecipe()
            recipe[parameter] = amount
            let out = try render(recipe, 0.18, 0.18, 0.18)
            let luminance = 0.2126 * out.x + 0.7152 * out.y + 0.0722 * out.z
            #expect(abs(luminance - 0.18) < 0.18 * 0.05, "\(parameter) \(amount)")
        }
    }

    @Test func saturationMinus100IsGray() throws {
        var recipe = EditRecipe()
        recipe[.saturation] = -100
        let out = try render(recipe, 0.6, 0.2, 0.1)
        #expect(abs(out.x - out.y) < 0.002 && abs(out.y - out.z) < 0.002)
    }

    /// Saturation and vibrance change colourfulness only: perceived lightness and hue stay.
    @Test(arguments: [(ParameterID.saturation, -100.0), (.saturation, 60.0), (.vibrance, -100.0), (.vibrance, 100.0)])
    func colorSlidersKeepLightnessAndHue(parameter: ParameterID, amount: Double) throws {
        var recipe = EditRecipe()
        recipe[parameter] = amount
        for color in [SIMD3<Double>(0.05, 0.2, 0.75), SIMD3(0.4, 0.25, 0.15), SIMD3(0.3, 0.5, 0.2)] {
            let input = SIMD3<Float>(color)
            let out = try render(recipe, color.x, color.y, color.z)
            #expect(
                abs(Self.oklabLightness(out) - Self.oklabLightness(input)) < 0.01, "\(parameter) \(amount) \(color)")
            if Self.oklabChroma(out) > 0.02 {
                #expect(abs(Self.oklabHue(out) - Self.oklabHue(input)) < 0.03, "\(parameter) \(amount) \(color)")
            }
        }
    }

    @Test(arguments: [ParameterID.saturation, .vibrance])
    func colorSlidersStayInGamut(parameter: ParameterID) throws {
        var recipe = EditRecipe()
        recipe[parameter] = 100
        for color in [SIMD3<Double>(0.8, 0.05, 0.03), SIMD3(0.05, 0.2, 0.75), SIMD3(0.6, 0.35, 0.22)] {
            let out = try render(recipe, color.x, color.y, color.z)
            #expect(out.min() >= -0.001 && out.max() <= 1.001, "\(parameter) \(color) → \(out)")
            #expect(Self.oklabChroma(out) >= Self.oklabChroma(SIMD3<Float>(color)) - 0.001)
        }
    }

    @Test func vibranceBoostsMutedColorsMoreAndProtectsSkin() throws {
        var recipe = EditRecipe()
        recipe[.vibrance] = 100
        func gain(_ color: SIMD3<Double>) throws -> Float {
            Self.oklabChroma(try render(recipe, color.x, color.y, color.z)) / Self.oklabChroma(SIMD3<Float>(color))
        }
        let muted = try gain([0.2, 0.25, 0.3])
        let vivid = try gain([0.05, 0.2, 0.75])
        let skin = try gain([0.6, 0.4, 0.3])
        let mutedGreen = try gain([0.3, 0.4, 0.3])
        #expect(muted > vivid)
        #expect(skin < mutedGreen)
    }

    @Test func vibranceMinus100KeepsSomeColorInSaturatedTones() throws {
        var recipe = EditRecipe()
        recipe[.vibrance] = -100
        let vivid = try render(recipe, 0.8, 0.05, 0.03)
        let muted = try render(recipe, 0.3, 0.27, 0.25)
        #expect(Self.oklabChroma(vivid) > 0.05)
        #expect(Self.oklabChroma(muted) < 0.005)
    }

    // MARK: - OKLab helpers (reference: Björn Ottosson, "A perceptual color space for image processing")

    private static func oklab(_ c: SIMD3<Float>) -> SIMD3<Float> {
        let l = 0.4122214708 * c.x + 0.5363325363 * c.y + 0.0514459929 * c.z
        let m = 0.2119034982 * c.x + 0.6806995451 * c.y + 0.1073969566 * c.z
        let s = 0.0883024619 * c.x + 0.2817188376 * c.y + 0.6299787005 * c.z
        let (l3, m3, s3) = (cbrt(l), cbrt(m), cbrt(s))
        return SIMD3(
            0.2104542553 * l3 + 0.7936177850 * m3 - 0.0040720468 * s3,
            1.9779984951 * l3 - 2.4285922050 * m3 + 0.4505937099 * s3,
            0.0259040371 * l3 + 0.7827717662 * m3 - 0.8086757660 * s3)
    }

    private static func oklabLightness(_ c: SIMD3<Float>) -> Float { oklab(c).x }

    private static func oklabChroma(_ c: SIMD3<Float>) -> Float {
        let lab = oklab(c)
        return (lab.y * lab.y + lab.z * lab.z).squareRoot()
    }

    private static func oklabHue(_ c: SIMD3<Float>) -> Float {
        let lab = oklab(c)
        return atan2(lab.z, lab.y)
    }
}

struct ThumbnailRendererTests {
    private func grayImage(_ value: UInt8) throws -> CGImage {
        let space = try #require(CGColorSpace(name: CGColorSpace.sRGB))
        let context = try #require(
            CGContext(
                data: nil, width: 8, height: 8, bitsPerComponent: 8, bytesPerRow: 32, space: space,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.setFillColor(
            CGColor(srgbRed: CGFloat(value) / 255, green: CGFloat(value) / 255, blue: CGFloat(value) / 255, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: 8, height: 8))
        return try #require(context.makeImage())
    }

    private func firstPixelBrightness(_ image: CGImage) throws -> Double {
        let space = try #require(CGColorSpace(name: CGColorSpace.sRGB))
        var pixel = [UInt8](repeating: 0, count: 4)
        let context = try #require(
            CGContext(
                data: &pixel, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4, space: space,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.draw(image, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        return Double(pixel[0])
    }

    @Test func neutralRecipeReturnsTheOriginal() async throws {
        let image = try grayImage(100)
        let rendered = await ThumbnailRenderer.render(image, recipe: EditRecipe())
        #expect(rendered === image)
    }

    @Test func editIsVisibleInThumbnail() async throws {
        let image = try grayImage(100)
        var recipe = EditRecipe()
        recipe[.exposure] = 1
        let rendered = try #require(await ThumbnailRenderer.render(image, recipe: recipe))
        #expect(rendered.width == image.width && rendered.height == image.height)
        #expect(try firstPixelBrightness(rendered) > 120)
    }

    /// A cropped photo's thumbnail is only the crop: no black bars where the cut-off part was.
    @Test func croppedThumbnailHasTheCroppedSizeWithoutBars() async throws {
        let image = try grayImage(100)
        var recipe = EditRecipe()
        recipe.geometry.crop = NormalizedRect(x: 0.5, y: 0, width: 0.5, height: 0.5)
        let rendered = try #require(await ThumbnailRenderer.render(image, recipe: recipe))
        #expect(rendered.width == 4 && rendered.height == 4)
        // Averaged over the whole thumbnail: black bars would pull it far below the photo's grey.
        #expect(abs(try firstPixelBrightness(rendered) - 100) < 6)
    }
}

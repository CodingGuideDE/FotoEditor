import CoreImage
import EditModel
import Foundation
import Testing

@testable import RenderEngine

struct DetailEffectsTests {
    private let space = RenderContext.workingColorSpace
    private let pipeline = RenderPipeline()
    private let extent = CGRect(x: 0, y: 0, width: 200, height: 100)

    private func pixel(_ image: CIImage, x: CGFloat, y: CGFloat) -> SIMD4<Float> {
        var values = [Float](repeating: 0, count: 4)
        RenderContext.shared.ciContext.render(
            image, toBitmap: &values, rowBytes: 16, bounds: CGRect(x: x, y: y, width: 1, height: 1), format: .RGBAf,
            colorSpace: space)
        return SIMD4(values[0], values[1], values[2], values[3])
    }

    private func grey(_ value: Double) throws -> CIImage {
        let color = try #require(CIColor(red: value, green: value, blue: value, alpha: 1, colorSpace: space))
        return CIImage(color: color).cropped(to: extent)
    }

    /// Dark left half, bright right half: a vertical edge at x = 100.
    private func edge() throws -> CIImage {
        let dark = try grey(0.1).cropped(to: CGRect(x: 0, y: 0, width: 100, height: 100))
        return try grey(0.5).cropped(to: CGRect(x: 100, y: 0, width: 100, height: 100)).composited(over: dark)
    }

    // MARK: Vignette

    @Test func negativeVignetteDarkensCornersNotCenter() throws {
        var recipe = EditRecipe()
        recipe[.vignetteAmount] = -100
        let out = pipeline.apply(recipe, to: try grey(0.4))
        #expect(abs(pixel(out, x: 100, y: 50).x - 0.4) < 0.005)
        #expect(pixel(out, x: 1, y: 1).x < 0.1)
    }

    @Test func positiveVignetteLightensCorners() throws {
        var recipe = EditRecipe()
        recipe[.vignetteAmount] = 100
        let out = pipeline.apply(recipe, to: try grey(0.4))
        #expect(pixel(out, x: 1, y: 1).x > 0.8)
        #expect(abs(pixel(out, x: 100, y: 50).x - 0.4) < 0.005)
    }

    @Test func amountControlsStrength() throws {
        func corner(_ amount: Double) throws -> Float {
            var recipe = EditRecipe()
            recipe[.vignetteAmount] = amount
            return pixel(pipeline.apply(recipe, to: try grey(0.4)), x: 5, y: 5).x
        }
        #expect(try corner(-30) > corner(-60))
        #expect(try corner(-60) > corner(-100))
    }

    @Test func higherMidpointLeavesMoreUntouched() throws {
        func edgeMiddle(_ midpoint: Double) throws -> Float {
            var recipe = EditRecipe()
            recipe[.vignetteAmount] = -100
            recipe[.vignetteMidpoint] = midpoint
            recipe[.vignetteFeather] = 20
            return pixel(pipeline.apply(recipe, to: try grey(0.4)), x: 100, y: 2).x  // top edge, middle
        }
        #expect(try edgeMiddle(100) > edgeMiddle(0))
    }

    @Test func vignetteFollowsTheCrop() throws {
        var recipe = EditRecipe()
        recipe[.vignetteAmount] = -100
        recipe.geometry.crop = NormalizedRect(x: 0.5, y: 0, width: 0.5, height: 1)
        let out = pipeline.apply(recipe, to: try grey(0.4))
        // Center of the cropped frame (x = 50 of 100) is untouched, its corners are dark.
        #expect(abs(pixel(out, x: 50, y: 50).x - 0.4) < 0.005)
        #expect(pixel(out, x: 1, y: 1).x < 0.1)
    }

    // MARK: Sharpening

    @Test func sharpeningIncreasesEdgeContrast() throws {
        var recipe = EditRecipe()
        recipe[.sharpenAmount] = 150
        recipe[.sharpenRadius] = 2
        let out = pipeline.apply(recipe, to: try edge())
        #expect(pixel(out, x: 98, y: 50).x < 0.1)  // dark side gets darker next to the edge
        #expect(pixel(out, x: 101, y: 50).x > 0.5)  // bright side brighter
        // Far from the edge nothing changes.
        #expect(abs(pixel(out, x: 20, y: 50).x - 0.1) < 0.002)
    }

    @Test func sharpeningRadiusScalesWithThePreview() throws {
        var recipe = EditRecipe()
        recipe[.sharpenAmount] = 150
        recipe[.sharpenRadius] = 3
        // At render scale 0.25 the 3 px radius is < 1 preview pixel: the halo stays near the edge.
        let preview = pipeline.apply(recipe, to: try edge(), renderScale: 0.25)
        let full = pipeline.apply(recipe, to: try edge(), renderScale: 1)
        #expect(abs(pixel(preview, x: 95, y: 50).x - 0.1) < abs(pixel(full, x: 95, y: 50).x - 0.1))
    }

    @Test func maskingKeepsFlatAreasUnsharpened() throws {
        // A faint texture (±2 %) on a flat grey: sharpening exaggerates it, masking keeps it.
        // Opaque grey 0.29…0.31 from the random generator's red channel.
        let textured = try #require(
            CIFilter(name: "CIRandomGenerator")?.outputImage?
                .applyingFilter(
                    "CIColorMatrix",
                    parameters: [
                        "inputRVector": CIVector(x: 0.02, y: 0, z: 0, w: 0),
                        "inputGVector": CIVector(x: 0.02, y: 0, z: 0, w: 0),
                        "inputBVector": CIVector(x: 0.02, y: 0, z: 0, w: 0),
                        "inputAVector": CIVector(x: 0, y: 0, z: 0, w: 0),
                        "inputBiasVector": CIVector(x: 0.29, y: 0.29, z: 0.29, w: 1),
                    ]
                )
                .cropped(to: extent))
        func spread(_ masking: Double) -> Float {
            var recipe = EditRecipe()
            recipe[.sharpenAmount] = 150
            recipe[.sharpenMasking] = masking
            let out = pipeline.apply(recipe, to: textured)
            let values = (0..<20).map { pixel(out, x: CGFloat(40 + $0 * 5), y: 50).x }
            return (values.max() ?? 0) - (values.min() ?? 0)
        }
        #expect(spread(100) < spread(0))
    }

    // MARK: Noise reduction

    @Test func colorNoiseReductionRemovesSpecklesButKeepsLuminance() throws {
        // Grey with a red/cyan checkerboard of equal luminance on top: pure colour noise.
        let red = try #require(CIColor(red: 0.4, green: 0.28, blue: 0.28, alpha: 1, colorSpace: space))
        let checker = CIFilter(
            name: "CICheckerboardGenerator",
            parameters: [
                "inputColor0": red,
                "inputColor1": try #require(CIColor(red: 0.25, green: 0.33, blue: 0.33, alpha: 1, colorSpace: space)),
                "inputWidth": 2, "inputSharpness": 1, "inputCenter": CIVector(x: 0, y: 0),
            ])?.outputImage?.cropped(to: extent)
        let noisy = try #require(checker)
        var recipe = EditRecipe()
        recipe[.noiseReductionColor] = 100
        let out = pixel(pipeline.apply(recipe, to: noisy), x: 101, y: 51)
        let before = pixel(noisy, x: 101, y: 51)
        // Less colour difference between red and green channels afterwards …
        #expect(abs(out.x - out.y) < abs(before.x - before.y))
        // … at the same luminance.
        let luma = { (p: SIMD4<Float>) in 0.2126 * p.x + 0.7152 * p.y + 0.0722 * p.z }
        #expect(abs(luma(out) - luma(before)) < 0.01)
    }

    @Test func luminanceNoiseReductionSmoothsNoise() throws {
        let noise = try #require(
            CIFilter(name: "CIRandomGenerator")?.outputImage?
                .applyingFilter("CIColorControls", parameters: [kCIInputSaturationKey: 0])
                .applyingFilter(
                    "CIColorMatrix",
                    parameters: [
                        "inputAVector": CIVector(x: 0, y: 0, z: 0, w: 0),
                        "inputBiasVector": CIVector(x: 0, y: 0, z: 0, w: 1),
                    ]
                )
                .cropped(to: extent))
        func spread(_ amount: Double) -> Float {
            var recipe = EditRecipe()
            recipe[.noiseReductionLuminance] = amount
            let out = pipeline.apply(recipe, to: noise)
            let values = (0..<20).map { pixel(out, x: CGFloat(40 + $0 * 5), y: 50).x }
            return (values.max() ?? 0) - (values.min() ?? 0)
        }
        #expect(spread(100) < spread(0))
    }

    // MARK: Fade and grain

    @Test func fadeLiftsBlacksAndLowersWhites() throws {
        var recipe = EditRecipe()
        recipe[.fade] = 100
        #expect(pixel(pipeline.apply(recipe, to: try grey(0)), x: 10, y: 10).x > 0.01)
        #expect(pixel(pipeline.apply(recipe, to: try grey(1)), x: 10, y: 10).x < 0.95)
        // Midtones move far less than black.
        let mid = pixel(pipeline.apply(recipe, to: try grey(0.18)), x: 10, y: 10).x
        #expect(abs(mid - 0.18) < 0.03)
    }

    /// Grey photo of `width` × width/2 pixels (grain size is relative to the frame).
    private func photo(_ value: Double, width: CGFloat = 2000) throws -> CIImage {
        try grey(value).transformed(by: CGAffineTransform(scaleX: width / 200, y: width / 200))
    }

    private func spread(_ image: CIImage) -> Float {
        let values = (0..<40).map { pixel(image, x: CGFloat(5 + $0 * 4), y: 50).x }
        return (values.max() ?? 0) - (values.min() ?? 0)
    }

    @Test func grainAddsNoiseAndStaysTheSame() throws {
        var recipe = EditRecipe()
        recipe[.grainAmount] = 60
        let first = pipeline.apply(recipe, to: try photo(0.18))
        #expect(spread(first) > 0.02)
        let second = pipeline.apply(recipe, to: try photo(0.18))
        #expect(pixel(first, x: 37, y: 41) == pixel(second, x: 37, y: 41))  // no flicker
        // Mean stays put: grain is zero-mean.
        let samples: [Float] = (0..<100).map { (i: Int) -> Float in
            pixel(first, x: CGFloat(i * 2), y: CGFloat(i % 100)).x
        }
        let mean = samples.reduce(0, +) / Float(samples.count)
        #expect(abs(mean - 0.18) < 0.02)
    }

    @Test func moreGrainIsStronger() throws {
        func grain(_ amount: Double) throws -> Float {
            var recipe = EditRecipe()
            recipe[.grainAmount] = amount
            return spread(pipeline.apply(recipe, to: try photo(0.3)))
        }
        #expect(try grain(20) < grain(80))
    }

    @Test func grainLooksTheSameAtEverySize() throws {
        // Relative to the frame: a 4× larger render has 4× larger grains with the same contrast.
        var recipe = EditRecipe()
        recipe[.grainAmount] = 80
        recipe[.grainSize] = 100
        let small = pipeline.apply(recipe, to: try photo(0.3, width: 1000))
        let large = pipeline.apply(recipe, to: try photo(0.3, width: 4000))
        let ratio = spread(large) / spread(small)
        #expect(ratio > 0.6 && ratio < 1.6, "ratio \(ratio)")
    }

    // MARK: General

    @Test func neutralSettingsChangeNothing() throws {
        var recipe = EditRecipe()
        recipe[.sharpenRadius] = 2.5  // shape settings without an amount
        recipe[.vignetteMidpoint] = 80
        recipe[.grainSize] = 90
        recipe[.grainRoughness] = 10
        let out = pipeline.apply(recipe, to: try edge())
        #expect(abs(pixel(out, x: 98, y: 50).x - 0.1) < 0.002)
        #expect(abs(pixel(out, x: 1, y: 1).x - 0.1) < 0.002)
    }

    @Test func emptyPixelsStayEmpty() throws {
        var recipe = EditRecipe()
        recipe[.vignetteAmount] = 100
        recipe[.sharpenAmount] = 150
        recipe[.noiseReductionColor] = 100
        recipe[.sharpenMasking] = 50
        recipe[.grainAmount] = 100
        recipe[.fade] = 100
        let transparent = CIImage(color: .clear).cropped(to: extent)
        let out = pixel(pipeline.apply(recipe, to: transparent), x: 2, y: 2)
        #expect(out == SIMD4<Float>(0, 0, 0, 0))
    }

    @Test func kernelsCompile() {
        #expect(VignetteKernel.kernel != nil)
        #expect(EffectKernels.fadeKernel != nil)
        #expect(EffectKernels.grainKernel != nil)
        #expect(DetailKernels.chromaMergeKernel != nil)
        #expect(DetailKernels.sharpenMaskKernel != nil)
    }
}

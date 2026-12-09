import CoreImage
import EditModel
import Foundation
import Testing

@testable import RenderEngine

struct LocalStageTests {
    private let space = RenderContext.workingColorSpace
    private let pipeline = RenderPipeline()
    private let extent = CGRect(x: 0, y: 0, width: 100, height: 100)

    private func grey(_ value: Double) throws -> CIImage {
        let color = try #require(CIColor(red: value, green: value, blue: value, alpha: 1, colorSpace: space))
        return CIImage(color: color).cropped(to: extent)
    }

    /// Linear RGB at a normalized position (top-left origin).
    private func pixel(_ image: CIImage, x: Double, y: Double) -> SIMD3<Float> {
        var values = [Float](repeating: 0, count: 4)
        RenderContext.shared.ciContext.render(
            image, toBitmap: &values, rowBytes: 16,
            bounds: CGRect(x: (x * 100).rounded(.down), y: ((1 - y) * 100).rounded(.down), width: 1, height: 1),
            format: .RGBAf, colorSpace: space)
        return SIMD3(values[0], values[1], values[2])
    }

    private func recipe(
        _ kind: MaskComponent.Kind, exposure: Double = 1, configure: (inout LocalAdjustmentMask) -> Void = { _ in }
    )
        -> EditRecipe
    {
        var mask = LocalAdjustmentMask(name: "M", components: [MaskComponent(kind: kind)])
        mask.adjustments[.exposure] = exposure
        configure(&mask)
        var recipe = EditRecipe()
        recipe.masks = [mask]
        return recipe
    }

    @Test func radialMaskBrightensOnlyInside() throws {
        let edited = pipeline.apply(recipe(.radialGradient(RadialGradientMask(feather: 0))), to: try grey(0.2))
        #expect(abs(pixel(edited, x: 0.5, y: 0.5).x - 0.4) < 0.005)  // +1 EV doubles linear values
        #expect(abs(pixel(edited, x: 0.02, y: 0.02).x - 0.2) < 0.002)
        #expect(edited.extent == extent)
    }

    @Test func linearMaskFadesTopToBottom() throws {
        let edited = pipeline.apply(recipe(.linearGradient(LinearGradientMask())), to: try grey(0.2))
        let top = pixel(edited, x: 0.5, y: 0.02).x
        let middle = pixel(edited, x: 0.5, y: 0.3).x
        let bottom = pixel(edited, x: 0.5, y: 0.9).x
        #expect(abs(top - 0.4) < 0.005)
        #expect(middle > 0.22 && middle < 0.38)
        #expect(abs(bottom - 0.2) < 0.002)
    }

    @Test func disabledOrNeutralMasksChangeNothing() throws {
        let kind = MaskComponent.Kind.radialGradient(RadialGradientMask())
        let disabled = pipeline.apply(recipe(kind) { $0.isEnabled = false }, to: try grey(0.2))
        let neutral = pipeline.apply(recipe(kind, exposure: 0), to: try grey(0.2))
        #expect(abs(pixel(disabled, x: 0.5, y: 0.5).x - 0.2) < 0.002)
        #expect(abs(pixel(neutral, x: 0.5, y: 0.5).x - 0.2) < 0.002)
    }

    @Test func masksApplyOnTopOfGlobalEdit() throws {
        var edit = recipe(.radialGradient(RadialGradientMask(feather: 0)))
        edit[.exposure] = 1  // global +1 EV, local another +1 EV
        let edited = pipeline.apply(edit, to: try grey(0.1))
        #expect(abs(pixel(edited, x: 0.5, y: 0.5).x - 0.4) < 0.005)
        #expect(abs(pixel(edited, x: 0.02, y: 0.02).x - 0.2) < 0.003)
    }

    @Test func maskStaysOnThePhotoWhenCropped() throws {
        // Oval of radius 20 px around the photo center; crop keeps only the right half.
        var edit = recipe(.radialGradient(RadialGradientMask(radiusX: 0.2, radiusY: 0.2, feather: 0)))
        edit.geometry.crop = NormalizedRect(x: 0.5, y: 0, width: 0.5, height: 1)
        let edited = pipeline.apply(edit, to: try grey(0.2))
        #expect(edited.extent == CGRect(x: 0, y: 0, width: 50, height: 100))
        // The photo center is now at the left edge of the cropped image.
        #expect(abs(pixel(edited, x: 0.05, y: 0.5).x - 0.4) < 0.005)
        #expect(abs(pixel(edited, x: 0.3, y: 0.5).x - 0.2) < 0.002)  // 30 px from the center
    }

    @Test func uncroppedExtentInvertsTheCrop() {
        let crop = NormalizedRect(x: 0.25, y: 0.1, width: 0.5, height: 0.8)
        let photo = LocalStage.uncroppedExtent(of: CGRect(x: 0, y: 0, width: 100, height: 80), crop: crop)
        let expected = CGRect(x: -50, y: -10, width: 200, height: 100)
        #expect(abs(photo.minX - expected.minX) < 1e-9 && abs(photo.minY - expected.minY) < 1e-9)
        #expect(photo.size == expected.size)
        let full = CGRect(x: 0, y: 0, width: 10, height: 10)
        #expect(LocalStage.uncroppedExtent(of: full, crop: .full) == full)
    }

    @Test func localSaturationKeepsOutsideColorful() throws {
        let colorful = try #require(CIColor(red: 0.4, green: 0.1, blue: 0.05, alpha: 1, colorSpace: space))
        var edit = recipe(.radialGradient(RadialGradientMask(feather: 0)), exposure: 0)
        edit.masks[0].adjustments[.saturation] = -100
        let edited = pipeline.apply(edit, to: CIImage(color: colorful).cropped(to: extent))
        let inside = pixel(edited, x: 0.5, y: 0.5)
        let outside = pixel(edited, x: 0.02, y: 0.02)
        #expect(abs(inside.x - inside.z) < 0.01)  // grey
        #expect(outside.x - outside.z > 0.3)  // untouched
    }
}

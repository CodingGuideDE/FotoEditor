import EditModel
import Foundation
import Testing

struct MaskModelTests {
    @Test func componentKindsRoundTripThroughJSON() throws {
        let mask = LocalAdjustmentMask(
            name: "Sky", isInverted: true, opacity: 80,
            components: [
                MaskComponent(kind: .linearGradient(LinearGradientMask())),
                MaskComponent(operation: .subtract, kind: .radialGradient(RadialGradientMask(rotationDegrees: 30))),
                MaskComponent(
                    operation: .intersect,
                    kind: .brush(
                        BrushMask(strokes: [
                            BrushMask.Stroke(
                                points: [NormalizedPoint(x: 0.1, y: 0.2)], radius: 5, feather: 50, flow: 100,
                                isEraser: true)
                        ]))),
            ])
        let data = try JSONEncoder().encode(mask)
        #expect(try JSONDecoder().decode(LocalAdjustmentMask.self, from: data) == mask)
        let json = try #require(String(data: data, encoding: .utf8))
        #expect(json.contains(#""type":"radialGradient""#))
    }

    @Test func localAdjustmentsClampAndConvert() {
        var adjustments = LocalAdjustments()
        #expect(adjustments.isNeutral)
        adjustments[.exposure] = 99
        adjustments[.saturation] = -30
        #expect(adjustments[.exposure] == ParameterDescriptor.descriptor(for: .exposure).range.upperBound)
        let recipe = adjustments.asRecipe
        #expect(recipe[.exposure] == adjustments[.exposure])
        #expect(recipe[.saturation] == -30)
        #expect(recipe[.contrast] == 0)
    }

    @Test func visibleEffectNeedsAdjustmentsAndOpacity() {
        var mask = LocalAdjustmentMask(name: "M", components: [MaskComponent(kind: .brush(BrushMask()))])
        #expect(!mask.hasVisibleEffect)
        mask.adjustments[.exposure] = 1
        #expect(mask.hasVisibleEffect)
        mask.opacity = 0
        #expect(!mask.hasVisibleEffect)
        mask.opacity = 100
        mask.isEnabled = false
        #expect(!mask.hasVisibleEffect)
    }
}

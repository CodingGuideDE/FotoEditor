import Foundation
import Testing

@testable import EditModel

struct ParameterMappingTests {
    @Test func neutralRecipeMapsToNeutralEngineValues() {
        let recipe = EditRecipe()
        let tone = ParameterMapping.tone(recipe.light)
        #expect(
            tone == ParameterMapping.Tone(exposureEV: 0, contrast: 0, highlights: 0, shadows: 0, whites: 0, blacks: 0))

        let wb = ParameterMapping.whiteBalance(recipe.color)
        #expect(wb.targetTemperature == ParameterMapping.WhiteBalance.referenceTemperature)
        #expect(wb.targetTint == 0)

        let color = ParameterMapping.color(recipe.color)
        #expect(color.vibranceAmount == 0)
        #expect(color.saturation == 1)
    }

    @Test func toneValuesAreNormalized() {
        var light = LightAdjustments()
        light.contrast = 100
        light.blacks = -100
        let tone = ParameterMapping.tone(light)
        #expect(tone.contrast == 1)
        #expect(tone.blacks == -1)
    }

    @Test func saturationRange() {
        var color = ColorAdjustments()
        color.saturation = -100
        #expect(ParameterMapping.color(color).saturation == 0)
        color.saturation = 100
        #expect(ParameterMapping.color(color).saturation == 2)
    }
}

struct ParameterDescriptorTests {
    @Test func formatting() {
        let exposure = ParameterDescriptor.descriptor(for: .exposure)
        let contrast = ParameterDescriptor.descriptor(for: .contrast)
        // Formatting follows the current locale; only sign handling is checked here.
        #expect(contrast.formatted(12).hasPrefix("+"))
        #expect(contrast.formatted(0) == "0")
        #expect(exposure.formatted(0.35).hasPrefix("+"))
        #expect(exposure.formatted(-1).hasPrefix("-") || exposure.formatted(-1).hasPrefix("−"))
    }

    @Test func groupsCoverAllParameters() {
        let grouped = AdjustmentGroup.allCases.flatMap { ParameterDescriptor.parameters(in: $0).map(\.id) }
        #expect(Set(grouped) == Set(ParameterID.allCases))
    }
}

import Foundation
import Testing

@testable import EditModel

struct HSLColorRangeModelTests {
    @Test func version3RecipeGetsNoColorRanges() throws {
        var v3 = EditRecipe()
        v3[.hslBlueSaturation] = 30
        var object = try #require(
            try JSONSerialization.jsonObject(with: RecipeCoder.encode(v3)) as? [String: Any])
        var hsl = try #require(object["hsl"] as? [String: Any])
        hsl["colorRanges"] = nil
        object["hsl"] = hsl
        object["schemaVersion"] = 3
        let recipe = try RecipeCoder.decode(try JSONSerialization.data(withJSONObject: object))
        #expect(recipe.schemaVersion == EditRecipe.currentSchemaVersion)
        #expect(recipe.hsl.colorRanges.isEmpty)
        #expect(recipe[.hslBlueSaturation] == 30)
    }

    @Test func version3StepKeepsUnknownGroups() throws {
        let json = #"{ "schemaVersion": 3, "hsl": {}, "geometry": { "marker": 1 } }"#
        let migrated = try RecipeCoder.migrateToV4(Data(json.utf8))
        let object = try #require(try JSONSerialization.jsonObject(with: migrated) as? [String: Any])
        #expect(object["geometry"] != nil)
        #expect((object["hsl"] as? [String: Any])?["colorRanges"] != nil)
        #expect(object["schemaVersion"] as? Int == 4)
    }

    @Test func colorRangesRoundTrip() throws {
        var recipe = EditRecipe()
        var range = HSLColorRange(lightness: 0.6, a: 0.05, b: 0.1)
        range.range = 70
        range.adjustments.saturation = -40
        recipe.hsl.colorRanges = [range]
        #expect(!recipe.isNeutral(.hsl))
        #expect(try RecipeCoder.decode(try RecipeCoder.encode(recipe)) == recipe)
    }

    @Test func rangeMapping() {
        var range = HSLColorRange(lightness: 0.6, a: 0, b: 0.1)  // hue 90°
        range.adjustments.hue = 100
        range.adjustments.luminance = -50
        let mid = ParameterMapping.colorRange(range)
        #expect(abs(mid.hue - .pi / 2) < 1e-9)
        #expect(abs(mid.chroma - 0.1) < 1e-9)
        #expect(mid.hueWidth == ParameterMapping.HSL.ColorRange.baseHueWidth)
        #expect(abs(mid.hueShift - ParameterMapping.HSL.maximumHueShift) < 1e-9)
        #expect(mid.luminance == -0.5)

        range.range = 0
        let narrow = ParameterMapping.colorRange(range)
        range.range = 100
        let wide = ParameterMapping.colorRange(range)
        #expect(abs(narrow.lightnessWidth * 4 - mid.lightnessWidth) < 1e-9)
        #expect(abs(wide.lightnessWidth - mid.lightnessWidth * 4) < 1e-9)
        #expect(wide.hueWidth <= .pi)
    }

    @Test func greyPickIgnoresHue() {
        let grey = ParameterMapping.colorRange(HSLColorRange(lightness: 0.5, a: 0.001, b: 0))
        #expect(grey.hueWidth == 0)
        #expect(grey.chromaWidth >= ParameterMapping.HSL.ColorRange.minimumChromaWidth)
    }

    @Test func rangeWithoutAdjustmentsHasNoEffect() {
        var hsl = HSLAdjustments()
        hsl.colorRanges = [HSLColorRange(lightness: 0.5, a: 0.1, b: 0)]
        #expect(ParameterMapping.hsl(hsl).isNeutral)
        hsl.colorRanges[0].adjustments.saturation = 10
        #expect(!ParameterMapping.hsl(hsl).isNeutral)
    }

    @Test func oklabRoundTrip() {
        let lab = OKLab.fromLinearSRGB(0.7, 0.3, 0.1)
        let rgb = OKLab.toLinearSRGB(lab.l, lab.a, lab.b)
        #expect(abs(rgb.r - 0.7) < 1e-6 && abs(rgb.g - 0.3) < 1e-6 && abs(rgb.b - 0.1) < 1e-6)
    }
}

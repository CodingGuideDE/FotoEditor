import Foundation
import Testing

@testable import EditModel

struct ColorToolsModelTests {
    @Test func everyHSLAndWheelParameterIsReachable() {
        var seen = Set<ParameterID>()
        for band in HSLBand.allCases {
            for component in ColorComponent.allCases {
                let parameter = ParameterID.hsl(band, component)
                #expect(parameter.group == .hsl)
                #expect(parameter.hslTarget?.band == band && parameter.hslTarget?.component == component)
                seen.insert(parameter)
            }
        }
        for wheel in ColorWheelID.allCases {
            for component in ColorComponent.wheelComponents {
                let parameter = ParameterID.grading(wheel, component)
                #expect(parameter.group == .colorGrading)
                #expect(parameter.wheelTarget?.wheel == wheel && parameter.wheelTarget?.component == component)
                seen.insert(parameter)
            }
        }
        #expect(seen.count == 8 * 4 + 4 * 3)
        #expect(ParameterID.allCases.filter { $0.group == .hsl }.count == 32)
        #expect(ParameterID.allCases.filter { $0.group == .colorGrading }.count == 14)
    }

    @Test func recipeSubscriptWritesTheRightBand() {
        var recipe = EditRecipe()
        recipe[.hslBlueLuminance] = -40
        recipe[.gradingShadowsHue] = 210
        #expect(recipe.hsl.blue.luminance == -40)
        #expect(recipe.hsl.red.isNeutral)
        #expect(recipe.colorGrading.shadows.hue == 210)
    }

    @Test func wheelHueAloneHasNoVisibleEffect() {
        var grading = ColorGrading()
        grading.shadows.hue = 200
        grading.balance = 30
        #expect(!grading.hasVisibleEffect)
        #expect(!grading.isNeutral)  // but there is something to reset
        grading.shadows.saturation = 10
        #expect(grading.hasVisibleEffect)
    }

    @Test func resetColorGradingRestoresBlending() {
        var recipe = EditRecipe()
        recipe[.gradingBlending] = 90
        recipe.reset(.colorGrading)
        #expect(recipe.colorGrading.blending == ColorGrading.neutralBlending)
        #expect(recipe.isNeutral)
    }
}

struct ColorToolsMigrationTests {
    @Test func version1RecipeGetsNeutralColorTools() throws {
        let json = """
            {
              "schemaVersion": 1,
              "light": { "exposure": 1.5, "contrast": 10, "highlights": -20, "shadows": 30, "whites": 0, "blacks": -5 },
              "color": { "temperature": 15, "tint": 0, "vibrance": 25, "saturation": -10 }
            }
            """
        let recipe = try RecipeCoder.decode(Data(json.utf8))
        #expect(recipe.schemaVersion == EditRecipe.currentSchemaVersion)
        #expect(recipe[.exposure] == 1.5)
        #expect(recipe.hsl.isNeutral)
        #expect(recipe.colorGrading.isNeutral)
    }

    @Test func version2RecipeKeepsUnknownGroups() throws {
        // v2 (crop, M3) adds "geometry". The v3 step must keep it and only add the color tools.
        let json = """
            { "schemaVersion": 2, "light": {}, "color": {}, "geometry": { "marker": 1 } }
            """
        let migrated = try RecipeCoder.migrateToV3(Data(json.utf8))
        let object = try #require(try JSONSerialization.jsonObject(with: migrated) as? [String: Any])
        #expect(object["geometry"] != nil)
        #expect(object["hsl"] != nil && object["colorGrading"] != nil)
        #expect(object["schemaVersion"] as? Int == 3)
    }

    @Test func colorToolsRoundTrip() throws {
        var recipe = EditRecipe()
        recipe[.hslGreenHue] = 35
        recipe[.gradingHighlightsSaturation] = 42
        recipe[.gradingBalance] = -20
        #expect(try RecipeCoder.decode(try RecipeCoder.encode(recipe)) == recipe)
    }
}

struct ColorToolsMappingTests {
    @Test func neutralMapsToNoEffect() {
        #expect(ParameterMapping.hsl(HSLAdjustments()).isNeutral)
        #expect(!ParameterMapping.grading(ColorGrading()).hasEffect)
    }

    @Test(arguments: [(0.0, 29.2), (120.0, 142.5), (240.0, 264.1)])
    func wheelHueMapsToTheSameOKLabHue(wheelHue: Double, oklabDegrees: Double) {
        let direction = OKLab.direction(forWheelHue: wheelHue)
        var degrees = atan2(direction.b, direction.a) * 180 / .pi
        if degrees < 0 { degrees += 360 }
        #expect(abs(degrees - oklabDegrees) < 0.5)
    }

    @Test func wheelSaturationScalesChroma() {
        var grading = ColorGrading()
        grading.global.hue = 90
        grading.global.saturation = 50
        let wheel = ParameterMapping.grading(grading).global
        let chroma = (wheel.a * wheel.a + wheel.b * wheel.b).squareRoot()
        #expect(abs(chroma - 0.5 * ParameterMapping.Grading.maximumChroma) < 1e-9)
    }

    @Test func balanceMovesBothEdgesTheSameWay() {
        var grading = ColorGrading()
        let neutral = ParameterMapping.grading(grading)
        grading.balance = 50
        let shifted = ParameterMapping.grading(grading)
        #expect(shifted.shadowEdge < neutral.shadowEdge)
        #expect(shifted.highlightEdge < neutral.highlightEdge)
        #expect(neutral.shadowEdge < neutral.highlightEdge)
    }

    @Test func hslValuesFollowBandOrder() {
        var hsl = HSLAdjustments()
        hsl.aqua.saturation = 50
        let mapped = ParameterMapping.hsl(hsl)
        #expect(mapped.saturation == [0, 0, 0, 0, 0.5, 0, 0, 0])
    }
}

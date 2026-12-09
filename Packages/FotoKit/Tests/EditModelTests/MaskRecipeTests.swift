import Foundation
import Testing

@testable import EditModel

struct MaskRecipeTests {
    @Test func schemaVersion4FixtureGetsEmptyMasks() throws {
        let json = """
            {
              "schemaVersion": 4,
              "light": { "exposure": 0.5, "contrast": 0, "highlights": 0, "shadows": 0, "whites": 0, "blacks": 0 },
              "color": { "temperature": 0, "tint": 0, "vibrance": 0, "saturation": 0 },
              "hsl": \(try String(decoding: JSONEncoder().encode(HSLAdjustments()), as: UTF8.self)),
              "colorGrading": \(try String(decoding: JSONEncoder().encode(ColorGrading()), as: UTF8.self))
            }
            """
        let recipe = try RecipeCoder.decode(Data(json.utf8))
        #expect(recipe.masks.isEmpty)
        #expect(recipe[.exposure] == 0.5)
        #expect(recipe.schemaVersion == EditRecipe.currentSchemaVersion)
    }

    @Test func schemaVersion1FixtureMigratesThroughAllSteps() throws {
        let json = """
            {
              "schemaVersion": 1,
              "light": { "exposure": 1, "contrast": 0, "highlights": 0, "shadows": 0, "whites": 0, "blacks": 0 },
              "color": { "temperature": 0, "tint": 0, "vibrance": 0, "saturation": 0 }
            }
            """
        let recipe = try RecipeCoder.decode(Data(json.utf8))
        #expect(recipe.masks.isEmpty)
        #expect(recipe[.exposure] == 1)
    }

    @Test func migrationKeepsUnknownKeys() throws {
        // A v2 key from the crop work must survive the v5 step untouched.
        let json = #"{ "schemaVersion": 4, "geometry": { "rotation": 90 } }"#
        let migrated = try RecipeCoder.migrateToV5(Data(json.utf8))
        let object = try #require(try JSONSerialization.jsonObject(with: migrated) as? [String: Any])
        #expect(object["geometry"] != nil)
        #expect((object["masks"] as? [Any])?.isEmpty == true)
        #expect(object["schemaVersion"] as? Int == 5)
    }

    @Test func masksRoundTrip() throws {
        var recipe = EditRecipe()
        var mask = LocalAdjustmentMask(
            name: "Sky", components: [MaskComponent(kind: .linearGradient(LinearGradientMask()))])
        mask.adjustments[.exposure] = -0.5
        recipe.masks = [mask]
        #expect(try RecipeCoder.decode(RecipeCoder.encode(recipe)) == recipe)
    }

    @Test func recipeWithMaskIsNotNeutral() {
        var recipe = EditRecipe()
        recipe.masks = [LocalAdjustmentMask(name: "M", components: [MaskComponent(kind: .brush(BrushMask()))])]
        #expect(!recipe.isNeutral)
    }
}

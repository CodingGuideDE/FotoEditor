import Foundation
import Testing

@testable import EditModel

/// Schema 16: a mask holds every adjustment group of the photo except geometry.
struct MaskToolsRecipeTests {
    private let v15 = """
        {
          "schemaVersion": 15,
          "masks": [{
            "id": "6C3F8C2E-6E7A-4C55-9C35-1D2A6F0B9A11", "name": "M", "isEnabled": true, "isInverted": false,
            "opacity": 80,
            "components": [{ "operation": "add", "kind": { "type": "subject", "subject": { "target": "subject", "points": [] } } }],
            "adjustments": { "exposure": 0.5, "contrast": 10, "highlights": -20, "shadows": 30, "whites": 0, "blacks": -5,
                             "temperature": 12, "tint": -3, "vibrance": 25, "saturation": -40,
                             "colorHue": 210, "colorAmount": 35 }
          }]
        }
        """

    @Test func version15MaskValuesMoveIntoTheirGroups() throws {
        // A complete v15 recipe: the current groups, with the old flat mask from `v15`.
        var object = try #require(
            try JSONSerialization.jsonObject(with: RecipeCoder.encode(EditRecipe())) as? [String: Any])
        let old = try #require(try JSONSerialization.jsonObject(with: Data(v15.utf8)) as? [String: Any])
        object["schemaVersion"] = 15
        object["masks"] = old["masks"]
        let recipe = try RecipeCoder.decode(JSONSerialization.data(withJSONObject: object))
        #expect(recipe.schemaVersion == EditRecipe.currentSchemaVersion)
        let mask = try #require(recipe.masks.first)
        #expect(mask.opacity == 80)
        let adjustments = mask.adjustments
        #expect(adjustments.light.exposure == 0.5)
        #expect(adjustments.light.contrast == 10)
        #expect(adjustments.light.highlights == -20)
        #expect(adjustments.light.shadows == 30)
        #expect(adjustments.light.blacks == -5)
        #expect(adjustments.color.temperature == 12)
        #expect(adjustments.color.tint == -3)
        #expect(adjustments.color.vibrance == 25)
        #expect(adjustments.color.saturation == -40)
        // The tint color was rendered as the global color grading wheel before, too.
        #expect(adjustments.colorGrading.global.hue == 210)
        #expect(adjustments.colorGrading.global.saturation == 35)
        #expect(adjustments.hsl.isNeutral)
        #expect(adjustments.curves.isNeutral)
        #expect(adjustments.detail.isNeutral)
        #expect(adjustments.effects.isNeutral)
    }

    @Test func migrationSetsTheVersionAndKeepsRecipesWithoutMasks() throws {
        let migrated = try RecipeCoder.migrateToV16(Data(#"{ "schemaVersion": 15 }"#.utf8))
        let object = try #require(try JSONSerialization.jsonObject(with: migrated) as? [String: Any])
        #expect(object["schemaVersion"] as? Int == 16)
        #expect(object["masks"] == nil)
    }

    @Test func everyGroupButGeometryRoundTrips() throws {
        var recipe = EditRecipe()
        recipe[.exposure] = 1
        recipe[.hsl(.blue, .saturation)] = -60
        recipe.curves.rgb = [CurvePoint(x: 0, y: 0.1), CurvePoint(x: 1, y: 1)]
        recipe[.grading(.shadows, .saturation)] = 40
        recipe[.sharpenAmount] = 50
        recipe[.grainAmount] = 30
        recipe.geometry.straighten = 5
        var adjustments = LocalAdjustments(recipe)
        #expect(adjustments.asRecipe.geometry.isNeutral, "geometry belongs to the photo")
        recipe.geometry = GeometryAdjustments()
        #expect(adjustments.asRecipe == recipe)
        #expect(LocalAdjustments.supports(.curves))
        #expect(!LocalAdjustments.supports(.geometry))
        adjustments[.fade] = 20
        let decoded = try JSONDecoder().decode(LocalAdjustments.self, from: JSONEncoder().encode(adjustments))
        #expect(decoded == adjustments)
        #expect(decoded.effects.fade == 20)
    }
}

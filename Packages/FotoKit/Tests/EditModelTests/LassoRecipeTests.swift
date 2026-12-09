import Foundation
import Testing

@testable import EditModel

struct LassoRecipeTests {
    @Test func version5RecipeLoadsAndIsBumped() throws {
        var recipe = EditRecipe()
        recipe[.exposure] = 0.5
        var object = try #require(
            try JSONSerialization.jsonObject(with: RecipeCoder.encode(recipe)) as? [String: Any])
        object["schemaVersion"] = 5
        let migrated = try RecipeCoder.migrateToV6(try JSONSerialization.data(withJSONObject: object))
        let migratedObject = try #require(try JSONSerialization.jsonObject(with: migrated) as? [String: Any])
        #expect(migratedObject["schemaVersion"] as? Int == 6)

        let decoded = try RecipeCoder.decode(try JSONSerialization.data(withJSONObject: object))
        #expect(decoded.schemaVersion == EditRecipe.currentSchemaVersion)
        #expect(decoded[.exposure] == 0.5)
    }

    @Test func recipeWithLassoMaskRoundTrips() throws {
        var recipe = EditRecipe()
        let region = LassoMask.Region(points: [
            NormalizedPoint(x: 0.1, y: 0.1), NormalizedPoint(x: 0.5, y: 0.2), NormalizedPoint(x: 0.3, y: 0.6),
        ])
        recipe.masks = [
            LocalAdjustmentMask(
                name: "Lasso 1", components: [MaskComponent(kind: .lasso(LassoMask(regions: [region])))])
        ]
        #expect(try RecipeCoder.decode(try RecipeCoder.encode(recipe)) == recipe)
    }
}

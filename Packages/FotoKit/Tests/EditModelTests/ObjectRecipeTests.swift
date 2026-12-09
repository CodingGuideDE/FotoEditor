import Foundation
import Testing

@testable import EditModel

struct ObjectRecipeTests {
    @Test func version11RecipeLoadsAndIsBumped() throws {
        var recipe = EditRecipe()
        recipe[.exposure] = 0.5
        var object = try #require(
            try JSONSerialization.jsonObject(with: RecipeCoder.encode(recipe)) as? [String: Any])
        object["schemaVersion"] = 11
        let migrated = try RecipeCoder.migrateToV12(try JSONSerialization.data(withJSONObject: object))
        let migratedObject = try #require(try JSONSerialization.jsonObject(with: migrated) as? [String: Any])
        #expect(migratedObject["schemaVersion"] as? Int == 12)

        let decoded = try RecipeCoder.decode(try JSONSerialization.data(withJSONObject: object))
        #expect(decoded.schemaVersion == EditRecipe.currentSchemaVersion)
        #expect(decoded[.exposure] == 0.5)
    }

    @Test func recipeWithObjectMaskRoundTrips() throws {
        var recipe = EditRecipe()
        let object = ObjectMask(prompts: [
            .init(point: NormalizedPoint(x: 0.4, y: 0.5)),
            .init(point: NormalizedPoint(x: 0.6, y: 0.2), isExcluded: true),
        ])
        recipe.masks = [LocalAdjustmentMask(name: "Object 1", components: [MaskComponent(kind: .object(object))])]
        #expect(try RecipeCoder.decode(try RecipeCoder.encode(recipe)) == recipe)

        let component = try JSONSerialization.jsonObject(with: JSONEncoder().encode(recipe.masks[0].components[0]))
        let kind = try #require((component as? [String: Any])?["kind"] as? [String: Any])
        #expect(kind["type"] as? String == "object")
    }

    /// A v13 object mask has no feather: it gets 0 (Vision's edge, as before); other kinds stay as they are.
    @Test func version13ObjectMaskGetsNoFeather() throws {
        var recipe = EditRecipe()
        recipe.masks = [
            LocalAdjustmentMask(
                name: "M",
                components: [
                    MaskComponent(kind: .object(ObjectMask(prompts: [.init(point: NormalizedPoint(x: 0.4, y: 0.5))]))),
                    MaskComponent(operation: .subtract, kind: .subject(SubjectMask(target: .person))),
                ])
        ]
        // Written as v13 wrote it: no `feather`.
        var json = try #require(try JSONSerialization.jsonObject(with: RecipeCoder.encode(recipe)) as? [String: Any])
        json["schemaVersion"] = 13
        var masks = try #require(json["masks"] as? [[String: Any]])
        var components = try #require(masks[0]["components"] as? [[String: Any]])
        var kind = try #require(components[0]["kind"] as? [String: Any])
        var objectMask = try #require(kind["object"] as? [String: Any])
        objectMask["feather"] = nil
        kind["object"] = objectMask
        components[0]["kind"] = kind
        masks[0]["components"] = components
        json["masks"] = masks
        let v13 = try JSONSerialization.data(withJSONObject: json)

        let migrated = try #require(
            try JSONSerialization.jsonObject(with: RecipeCoder.migrateToV14(v13)) as? [String: Any])
        #expect(migrated["schemaVersion"] as? Int == 14)
        let migratedComponents = try #require(
            (migrated["masks"] as? [[String: Any]])?.first?["components"] as? [[String: Any]])
        let migratedObject = try #require(
            (migratedComponents[0]["kind"] as? [String: Any])?["object"] as? [String: Any])
        #expect(migratedObject["feather"] as? Double == 0)
        let subject = try #require((migratedComponents[1]["kind"] as? [String: Any])?["subject"] as? [String: Any])
        #expect(subject["feather"] == nil)

        let decoded = try RecipeCoder.decode(v13)
        #expect(decoded.schemaVersion == EditRecipe.currentSchemaVersion)
        #expect(decoded.masks == recipe.masks)
    }

    @Test func featherRoundTripsAndIsNotPartOfTheDetection() throws {
        let clicks = [ObjectMask.Prompt(point: NormalizedPoint(x: 0.4, y: 0.5))]
        let soft = ObjectMask(prompts: clicks, feather: 60)
        var recipe = EditRecipe()
        recipe.masks = [
            LocalAdjustmentMask(name: "Soft", components: [MaskComponent(kind: .object(soft))]),
            LocalAdjustmentMask(name: "Hard", components: [MaskComponent(kind: .object(ObjectMask(prompts: clicks)))]),
        ]
        #expect(try RecipeCoder.decode(try RecipeCoder.encode(recipe)) == recipe)
        // Same clicks, different feather: one detection, computed once.
        #expect(soft.detection == ObjectMask(prompts: clicks))
        #expect(recipe.objectMasks == [ObjectMask(prompts: clicks)])
    }

    @Test func seedIsTheFirstIncludedClick() {
        let a = NormalizedPoint(x: 0.1, y: 0.1)
        let b = NormalizedPoint(x: 0.2, y: 0.2)
        let c = NormalizedPoint(x: 0.3, y: 0.3)
        #expect(ObjectMask().seed == nil)
        #expect(ObjectMask().refinements.isEmpty)
        // An excluded click before the first included one stays a refinement.
        let object = ObjectMask(prompts: [.init(point: a, isExcluded: true), .init(point: b), .init(point: c)])
        #expect(object.seed?.point == b)
        #expect(object.refinements.map(\.point) == [a, c])
        #expect(ObjectMask(prompts: [.init(point: a, isExcluded: true)]).seed == nil)
    }

    @Test func onlyObjectsWithASeedNeedVision() {
        var recipe = EditRecipe()
        let picked = ObjectMask(prompts: [.init(point: NormalizedPoint(x: 0.5, y: 0.5))])
        recipe.masks = [
            LocalAdjustmentMask(name: "Empty", components: [MaskComponent(kind: .object(ObjectMask()))]),
            LocalAdjustmentMask(name: "Picked", components: [MaskComponent(kind: .object(picked))]),
        ]
        #expect(recipe.objectMasks == [picked])
    }
}

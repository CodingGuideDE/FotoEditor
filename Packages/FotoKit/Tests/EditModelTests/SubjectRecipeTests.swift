import Foundation
import Testing

@testable import EditModel

struct SubjectRecipeTests {
    @Test func version10RecipeLoadsAndIsBumped() throws {
        var recipe = EditRecipe()
        recipe[.exposure] = 0.5
        var object = try #require(
            try JSONSerialization.jsonObject(with: RecipeCoder.encode(recipe)) as? [String: Any])
        object["schemaVersion"] = 10
        let migrated = try RecipeCoder.migrateToV11(try JSONSerialization.data(withJSONObject: object))
        let migratedObject = try #require(try JSONSerialization.jsonObject(with: migrated) as? [String: Any])
        #expect(migratedObject["schemaVersion"] as? Int == 11)

        let decoded = try RecipeCoder.decode(try JSONSerialization.data(withJSONObject: object))
        #expect(decoded.schemaVersion == EditRecipe.currentSchemaVersion)
        #expect(decoded[.exposure] == 0.5)
    }

    @Test func recipeWithSubjectMasksRoundTrips() throws {
        var recipe = EditRecipe()
        recipe.masks = [
            LocalAdjustmentMask(
                name: "Subject 1",
                components: [
                    MaskComponent(
                        kind: .subject(SubjectMask(target: .subject, points: [NormalizedPoint(x: 0.3, y: 0.6)]))),
                    MaskComponent(operation: .subtract, kind: .subject(SubjectMask(target: .person))),
                ]),
            LocalAdjustmentMask(
                name: "Background 1", components: [MaskComponent(kind: .subject(SubjectMask(target: .background)))]),
        ]
        let decoded = try RecipeCoder.decode(try RecipeCoder.encode(recipe))
        #expect(decoded == recipe)
    }

    @Test func subjectIsStoredWithTypeDiscriminator() throws {
        let component = MaskComponent(kind: .subject(SubjectMask(target: .person)))
        let object = try #require(
            try JSONSerialization.jsonObject(with: JSONEncoder().encode(component)) as? [String: Any])
        let kind = try #require(object["kind"] as? [String: Any])
        #expect(kind["type"] as? String == "subject")
        #expect((kind["subject"] as? [String: Any])?["target"] as? String == "person")
    }

    @Test func requiredDetectionsCollectAllMasks() {
        var recipe = EditRecipe()
        #expect(recipe.requiredDetections.isEmpty)
        recipe.masks = [
            LocalAdjustmentMask(name: "A", components: [MaskComponent(kind: .brush(BrushMask()))]),
            LocalAdjustmentMask(
                name: "B",
                components: [
                    MaskComponent(kind: .subject(SubjectMask(target: .background))),
                    MaskComponent(kind: .subject(SubjectMask(target: .person))),
                ]),
        ]
        #expect(recipe.requiredDetections == [.subjects, .people])
    }
}

import Foundation
import Testing

@testable import EditModel

/// Edit versions of one photo (ADR-009).
struct EditVersionSetTests {
    private func recipe(exposure: Double) -> EditRecipe {
        var recipe = EditRecipe()
        recipe[.exposure] = exposure
        return recipe
    }

    @Test func startsWithOneVersion() {
        let set = EditVersionSet(recipe: recipe(exposure: 1))
        #expect(set.versions.count == 1)
        #expect(!set.hasSeveral)
        #expect(set.active.recipe == recipe(exposure: 1))
        #expect(set.active.name == EditVersionSet.defaultName(number: 1))
    }

    @Test func addingActivatesTheNewVersionAndKeepsTheOld() {
        var set = EditVersionSet(recipe: recipe(exposure: 1))
        let first = set.activeID
        let second = set.add(recipe(exposure: -1))
        #expect(set.activeID == second.id)
        #expect(second.name == EditVersionSet.defaultName(number: 2))
        let activated = set.activate(first)
        #expect(activated == recipe(exposure: 1))
        #expect(set.activeID == first)
        let missing = set.activate(UUID())
        #expect(missing == nil)
    }

    @Test func updateActiveOnlyChangesTheActiveVersion() {
        var set = EditVersionSet(recipe: recipe(exposure: 1))
        let first = set.activeID
        set.add(recipe(exposure: 2))
        set.updateActive(recipe(exposure: 3))
        #expect(set.versions.first { $0.id == first }?.recipe == recipe(exposure: 1))
        #expect(set.active.recipe == recipe(exposure: 3))
    }

    @Test func removingTheActiveVersionActivatesItsNeighborAndNeverTheLast() {
        var set = EditVersionSet(recipe: recipe(exposure: 1))
        let first = set.activeID
        let removedOnly = set.remove(first)
        #expect(!removedOnly, "the only version stays")
        let second = set.add(recipe(exposure: 2)).id
        let third = set.add(recipe(exposure: 3)).id
        set.activate(second)
        let removedSecond = set.remove(second)
        #expect(removedSecond)
        #expect(set.activeID == third)
        let removedThird = set.remove(third)
        #expect(removedThird)
        #expect(set.activeID == first)
    }

    @Test func namesStayUniqueAndEmptyRenamesAreIgnored() {
        var set = EditVersionSet(recipe: EditRecipe())
        let second = set.add(EditRecipe()).id
        set.add(EditRecipe())
        set.remove(second)
        // "Version 1" and "Version 3" remain; the next one must not repeat "Version 3".
        #expect(set.nextDefaultName == EditVersionSet.defaultName(number: 4))
        set.rename(set.activeID, to: "  Warm  ")
        #expect(set.active.name == "Warm")
        set.rename(set.activeID, to: "   ")
        #expect(set.active.name == "Warm")
    }

    @Test func coderRoundTripsAndMigratesOldEdits() throws {
        var set = EditVersionSet(recipe: recipe(exposure: 1))
        set.add(recipe(exposure: -2), name: "Dark")
        let decoded = try EditVersionCoder.decode(EditVersionCoder.encode(set))
        #expect(decoded == set)

        // A version written by an older schema is migrated on reading.
        let old =
            #"{"schemaVersion":1,"light":{"exposure":0.5,"contrast":0,"highlights":0,"shadows":0,"whites":0,"blacks":0},"color":{"temperature":0,"tint":0,"vibrance":0,"saturation":0}}"#
        let id = UUID()
        let stored = """
            {"activeID":"\(id.uuidString)","versions":[{"id":"\(id.uuidString)","name":"Old","createdAt":0,"recipe":"\(Data(old.utf8).base64EncodedString())"}]}
            """
        let migrated = try EditVersionCoder.decode(Data(stored.utf8))
        #expect(migrated.active.recipe.light.exposure == 0.5)
        #expect(migrated.active.recipe.schemaVersion == EditRecipe.currentSchemaVersion)
    }
}

import Foundation
import Testing

@testable import EditModel

struct UserPresetTests {
    private func edited() -> EditRecipe {
        var recipe = EditRecipe()
        recipe[.exposure] = 0.7
        recipe[.contrast] = 25
        recipe[.saturation] = -40
        recipe[.vignetteAmount] = -30
        recipe[.sharpenAmount] = 60
        recipe.curves[.rgb] = [CurvePoint(x: 0, y: 0.05), CurvePoint(x: 0.5, y: 0.55), CurvePoint(x: 1, y: 1)]
        recipe.geometry.quarterTurns = 1
        return recipe
    }

    @Test func savesOnlyTheChosenGroups() {
        let preset = UserPreset(title: "Mine", recipe: edited(), groups: [.light, .curves])
        #expect(preset.values[ParameterID.exposure.rawValue] == 0.7)
        #expect(preset.values[ParameterID.whites.rawValue] == 0)  // neutral values of a group count too
        #expect(preset.values[ParameterID.saturation.rawValue] == nil)
        #expect(preset.values[ParameterID.sharpenAmount.rawValue] == nil)
        #expect(preset.curves[CurveChannel.rgb.rawValue]?.count == 3)
        #expect(preset.groups == [.light, .curves])
    }

    @Test func applyingGivesTheSavedLookOnAnotherPhoto() {
        let saved = UserPreset(title: "Mine", recipe: edited(), groups: UserPreset.defaultGroups)
        var other = EditRecipe()
        other[.saturation] = 50
        other[.sharpenAmount] = 20
        let applied = other.applying(saved.preset, intensity: 100, catalog: [saved.preset])
        #expect(applied[.exposure] == 0.7)
        #expect(applied[.saturation] == -40)
        #expect(applied[.vignetteAmount] == -30)
        #expect(applied[.sharpenAmount] == 20)  // detail is not in the default groups
        #expect(applied.geometry.quarterTurns == 0)  // geometry is never part of a preset
        #expect(applied.curves[.rgb] == edited().curves[.rgb])
        // Recognized as applied, so the intensity can change and removing restores the photo.
        #expect(applied.intactLook(in: [saved.preset])?.preset.id == saved.preset.id)
        #expect(applied.removingLook(catalog: [saved.preset]) == other)
    }

    @Test func fileRoundTrips() throws {
        let saved = UserPreset(title: "Warm & Soft", recipe: edited(), groups: [.color, .effects])
        let loaded = try UserPreset.decoded(from: saved.encoded())
        #expect(loaded.id == saved.id && loaded.title == saved.title && loaded.values == saved.values)
        #expect(abs(loaded.created.timeIntervalSince(saved.created)) < 1)
        #expect(loaded.preset.id.hasPrefix(UserPreset.idPrefix))
        #expect(loaded.preset.collection == .user)
    }

    @Test func newerFormatIsRejected() throws {
        var object = try #require(
            try JSONSerialization.jsonObject(
                with: UserPreset(title: "X", recipe: EditRecipe(), groups: [.light]).encoded())
                as? [String: Any])
        object["formatVersion"] = UserPreset.currentFormatVersion + 1
        #expect(throws: UserPreset.Error.self) {
            try UserPreset.decoded(from: try JSONSerialization.data(withJSONObject: object))
        }
    }
}

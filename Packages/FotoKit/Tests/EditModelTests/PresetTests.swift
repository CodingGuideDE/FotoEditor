import Foundation
import Testing

@testable import EditModel

struct BuiltInPresetTests {
    @Test func enoughPresetsInEveryCollection() {
        #expect(BuiltInPresets.all.count >= 20)
        // "My Presets" holds only the user's own presets.
        for collection in PresetCollection.allCases where collection != .user {
            #expect(!BuiltInPresets.presets(in: collection).isEmpty)
        }
        #expect(BuiltInPresets.presets(in: .user).isEmpty)
    }

    @Test func idsAreUniqueAndTitlesSet() {
        let ids = BuiltInPresets.all.map(\.id)
        #expect(Set(ids).count == ids.count)
        #expect(BuiltInPresets.all.allSatisfy { !$0.title.isEmpty })
    }

    @Test(arguments: BuiltInPresets.all)
    func presetIsWellFormed(preset: Preset) {
        // Exposure belongs to the photo, never to a look.
        #expect(!preset.parameters.contains(.exposure))
        for (parameter, value) in preset.values {
            #expect(ParameterDescriptor.descriptor(for: parameter).range.contains(value), "\(parameter)")
        }
        for (channel, curve) in preset.curves {
            #expect(CurveChannel.toneChannels.contains(channel))
            #expect(curve.first?.x == 0 && curve.last?.x == 1)
            #expect(curve.allSatisfy { (0...1).contains($0.y) })
            #expect(curve.count <= CurveAdjustments.maximumPoints)
            #expect(zip(curve, curve.dropFirst()).allSatisfy { $0.x < $1.x && $0.y <= $1.y }, "monotonic")
        }
    }

    @Test func distinctLookCollectionsHaveSeveralPresets() {
        #expect(BuiltInPresets.presets(in: .cinema).count >= 5)
        #expect(BuiltInPresets.presets(in: .creative).count >= 5)
    }

    @Test func effectsAndDetailFromAPresetFollowTheIntensity() throws {
        let noir = try #require(BuiltInPresets.preset(id: "bw.noir"))
        let half = EditRecipe().applying(noir, intensity: 50)
        #expect(half[.vignetteAmount] == -20)
        #expect(half[.sharpenAmount] == 15)
        #expect(half.intactLook()?.intensity == 50)
        #expect(half.removingLook() == EditRecipe())
    }
}

struct PresetApplicationTests {
    private let preset = Preset(
        id: "test.a", title: "A", collection: .natural, values: [.contrast: 40, .saturation: -20],
        offsets: [.temperature: 10], toneCurve: [CurvePoint(x: 0, y: 0.2), CurvePoint(x: 1, y: 1)])
    private let other = Preset(id: "test.b", title: "B", collection: .film, values: [.vibrance: 30])
    private var presets: [Preset] { [preset, other] }

    private func base() -> EditRecipe {
        var recipe = EditRecipe()
        recipe[.exposure] = 0.5
        recipe[.contrast] = 10
        recipe[.temperature] = -20
        return recipe
    }

    @Test func fullIntensitySetsTheValues() {
        let applied = base().applying(preset, intensity: 100, catalog: presets)
        #expect(applied[.contrast] == 40)
        #expect(applied[.saturation] == -20)
        #expect(applied[.temperature] == -10)  // relative: −20 + 10
        #expect(applied[.exposure] == 0.5)  // untouched
        #expect(applied.curves.rgb == preset.toneCurve)
        #expect(applied.look?.presetID == "test.a")
    }

    @Test func intensityInterpolatesAndExtrapolates() {
        let half = base().applying(preset, intensity: 50, catalog: presets)
        #expect(half[.contrast] == 25)
        #expect(half[.temperature] == -15)
        #expect(abs((half.curves.rgb.first?.y ?? 0) - 0.1) < 1e-12)

        let zero = base().applying(preset, intensity: 0, catalog: presets)
        #expect(zero[.contrast] == 10)
        #expect(zero.curves.rgb == CurveChannel.rgb.neutralPoints)

        let strong = base().applying(preset, intensity: 150, catalog: presets)
        #expect(strong[.contrast] == 55)
        #expect(strong[.saturation] == -30)
    }

    @Test func extrapolationIsClampedToTheRange() {
        let extreme = Preset(id: "x", title: "X", collection: .natural, values: [.contrast: 100])
        var recipe = EditRecipe()
        recipe[.contrast] = 0
        #expect(recipe.applying(extreme, intensity: 150)[.contrast] == 100)
    }

    @Test func changingIntensityStartsFromTheOriginalBase() {
        let applied = base().applying(preset, intensity: 100, catalog: presets).applying(
            preset, intensity: 30, catalog: presets)
        #expect(abs(applied[.contrast] - 19) < 1e-9)
        #expect(applied.intactLook(in: presets)?.intensity == 30)
    }

    @Test func switchingPresetsDoesNotStack() {
        let switched = base().applying(preset, intensity: 100, catalog: presets).applying(
            other, intensity: 100, catalog: presets)
        #expect(switched[.contrast] == 10)  // back to before A
        #expect(switched[.temperature] == -20)
        #expect(switched.curves.rgb == CurveChannel.rgb.neutralPoints)
        #expect(switched[.vibrance] == 30)
        #expect(switched.look?.presetID == "test.b")
    }

    @Test func removingRestoresTheStateBefore() {
        let original = base()
        let removed = original.applying(preset, intensity: 80, catalog: presets).removingLook(catalog: presets)
        #expect(removed == original)
    }

    @Test func manualChangesEndTheLookAndAreKept() {
        var edited = base().applying(preset, intensity: 100, catalog: presets)
        #expect(edited.intactLook(in: presets) != nil)
        edited[.contrast] = 70  // the user keeps grading
        #expect(edited.intactLook(in: presets) == nil)

        // Applying another preset starts from the edited state; nothing is reverted.
        let next = edited.applying(other, intensity: 100, catalog: presets)
        #expect(next[.contrast] == 70)
        #expect(next[.saturation] == -20)
        #expect(next.removingLook(catalog: presets)[.vibrance] == 0)
    }

    @Test func intactLookIsFoundAfterSaving() throws {
        let applied = base().applying(BuiltInPresets.all[0], intensity: 60)
        let decoded = try RecipeCoder.decode(RecipeCoder.encode(applied))
        #expect(decoded == applied)
        #expect(decoded.intactLook()?.intensity == 60)
    }

    @Test func wheelHueTakesTheShortWayAndJumpsWhenInvisible() {
        // 350° → 10° goes through 0°, not through 180°.
        #expect(abs(EditRecipe.interpolatedHue(from: 350, to: 10, t: 0.5, fromIsVisible: true) - 0) < 1e-9)
        #expect(abs(EditRecipe.interpolatedHue(from: 10, to: 350, t: 0.25, fromIsVisible: true) - 5) < 1e-9)
        // Without saturation the old hue isn't visible: take the target directly.
        #expect(EditRecipe.interpolatedHue(from: 0, to: 200, t: 0.1, fromIsVisible: false) == 200)
    }

    @Test func channelCurvesAreInterpolatedAndRestored() {
        let film = Preset(
            id: "test.c", title: "C", collection: .film,
            channelCurves: [.blue: [CurvePoint(x: 0, y: 0.2), CurvePoint(x: 1, y: 0.8)]])
        var original = base()
        original.curves.red = [CurvePoint(x: 0, y: 0), CurvePoint(x: 0.5, y: 0.6), CurvePoint(x: 1, y: 1)]
        let half = original.applying(film, intensity: 50, catalog: [film])
        #expect(abs((half.curves.blue.first?.y ?? 0) - 0.1) < 1e-12)
        #expect(half.curves.red == original.curves.red)  // channels the preset doesn't set stay
        #expect(half.intactLook(in: [film])?.intensity == 50)
        #expect(half.removingLook(catalog: [film]) == original)

        var edited = half
        edited.curves.blue[0].y = 0.3
        #expect(edited.intactLook(in: [film]) == nil)
    }

    @Test func version14LookMovesItsToneCurve() throws {
        let curve = [CurvePoint(x: 0, y: 0.1), CurvePoint(x: 1, y: 1)]
        var object = try #require(
            try JSONSerialization.jsonObject(with: RecipeCoder.encode(base())) as? [String: Any])
        object["schemaVersion"] = 14
        object["look"] = [
            "presetID": "film.faded", "intensity": 80, "baseValues": ["contrast": 10],
            "baseToneCurve": try JSONSerialization.jsonObject(with: JSONEncoder().encode(curve)),
        ]
        var effects = try #require(object["effects"] as? [String: Any])
        for key in ["grainAmount", "grainSize", "grainRoughness", "fade"] { effects[key] = nil }
        object["effects"] = effects
        let recipe = try RecipeCoder.decode(try JSONSerialization.data(withJSONObject: object))
        #expect(recipe.look?.baseCurves == ["rgb": curve])
        #expect(recipe.effects == EffectsAdjustments())
        #expect(recipe.schemaVersion == EditRecipe.currentSchemaVersion)
    }

    @Test func version8RecipeHasNoLook() throws {
        var object = try #require(
            try JSONSerialization.jsonObject(with: RecipeCoder.encode(base())) as? [String: Any])
        object["look"] = nil
        object["schemaVersion"] = 8
        let recipe = try RecipeCoder.decode(try JSONSerialization.data(withJSONObject: object))
        #expect(recipe.look == nil)
        #expect(recipe.schemaVersion == EditRecipe.currentSchemaVersion)
        #expect(recipe[.contrast] == 10)
    }
}

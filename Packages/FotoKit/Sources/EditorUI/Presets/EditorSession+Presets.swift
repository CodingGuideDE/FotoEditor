import EditModel
import Foundation

/// Preset intents (PRODUCT_SPEC.md §8). A preset writes interpolated values into the recipe,
/// so the sliders of the other tools show the look and grading continues from there.
extension EditorSession {
    /// The applied preset whose values are still untouched; only then the intensity is adjustable.
    public var intactPreset: (preset: Preset, intensity: Double)? {
        recipe.intactLook(in: presetCatalog)
    }

    /// Built-in and own presets: where an applied preset is looked up, so an own preset can be
    /// blended and replaced like a built-in one.
    public var presetCatalog: [Preset] {
        BuiltInPresets.all + UserPresetLibrary.shared.catalog
    }

    /// The preset applied last, also when its values have been changed since.
    public var appliedPresetID: String? {
        recipe.look?.presetID
    }

    /// Applies `preset` at full intensity (or at the current intensity when switching from an
    /// untouched preset), as one undo step.
    public func applyPreset(_ preset: Preset, actionName: String) {
        guard intactPreset?.preset.id != preset.id else { return }
        let before = recipe
        let intensity = intactPreset?.intensity ?? LookReference.defaultIntensity
        isShowingOriginal = false
        recipe = recipe.applying(preset, intensity: intensity, catalog: presetCatalog)
        registerUndo(restoring: before, actionName: actionName)
    }

    /// Live change while dragging the intensity slider. Undo is recorded by `endInteraction()`.
    public func setPresetIntensity(_ intensity: Double) {
        guard let applied = intactPreset else { return }
        isShowingOriginal = false
        recipe = recipe.applying(applied.preset, intensity: intensity, catalog: presetCatalog)
    }

    /// Back to the state before the preset (if untouched), as one undo step.
    public func removePreset(actionName: String) {
        guard recipe.look != nil else { return }
        let before = recipe
        recipe = recipe.removingLook(catalog: presetCatalog)
        registerUndo(restoring: before, actionName: actionName)
    }

    // MARK: Own presets

    /// Saves the current edit's `groups` as a new own preset and shows the own presets.
    @discardableResult
    public func saveUserPreset(title: String, groups: Set<AdjustmentGroup>) throws -> UserPreset {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let library = UserPresetLibrary.shared
        let preset = UserPreset(
            title: trimmed.isEmpty ? library.suggestedTitle() : trimmed, recipe: recipe, groups: groups)
        try library.save(preset)
        presetCollection = .user
        return preset
    }

    /// Presets shown for `collection`.
    func presets(in collection: PresetCollection) -> [Preset] {
        collection == .user ? UserPresetLibrary.shared.catalog : BuiltInPresets.presets(in: collection)
    }
}

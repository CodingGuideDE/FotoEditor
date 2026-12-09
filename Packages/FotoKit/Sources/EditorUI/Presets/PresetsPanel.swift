import DesignSystem
import EditModel
import SwiftUI

/// Presets tool (DESIGN_GUIDELINES.md §5): collections as chips, a two-column grid of live
/// thumbnails below. Clicking a preset applies it; the intensity slider sits fixed at the
/// bottom of the inspector (PresetIntensityBar).
// SPEC: Favorites, own presets and LUTs follow later in M4 (PRODUCT_SPEC.md §8, P1).
struct PresetsPanel: View {
    @Bindable var session: EditorSession

    private var title: String { EditorTool.presets.title }
    private let columns = [
        GridItem(.flexible(), spacing: DS.Spacing.s), GridItem(.flexible(), spacing: DS.Spacing.s),
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.m) {
            SectionHeader(
                title,
                isModified: session.recipe.look != nil,
                resetLabel: String(localized: "Remove Preset", bundle: .module)
            ) {
                session.removePreset(actionName: String(localized: "Remove Preset", bundle: .module))
            }
            collectionChips
            if session.appliedPresetID != nil, session.intactPreset == nil {
                Text(
                    String(localized: "Adjusted after applying. Choose a preset again to start over.", bundle: .module)
                )
                .font(.captionText)
                .foregroundStyle(Color.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            }
            LazyVGrid(columns: columns, spacing: DS.Spacing.m) {
                ForEach(BuiltInPresets.presets(in: session.presetCollection)) { preset in
                    PresetTile(
                        title: preset.title, image: session.presetThumbnails.images[preset.id],
                        isSelected: session.appliedPresetID == preset.id
                    ) {
                        session.applyPreset(
                            preset, actionName: String(localized: "Apply Preset \(preset.title)", bundle: .module))
                    }
                }
            }
        }
        .task(id: ThumbnailTrigger(source: session.source.map { ObjectIdentifier($0.image) }, base: baseRecipe)) {
            await refreshThumbnails()
        }
    }

    private var collectionChips: some View {
        ScrollView(.horizontal) {
            HStack(spacing: DS.Spacing.xs) {
                ForEach(PresetCollection.allCases) { collection in
                    let isSelected = session.presetCollection == collection
                    Button {
                        session.presetCollection = collection
                    } label: {
                        Text(collection.title)
                            .font(.controlLabel)
                            .padding(.horizontal, DS.Spacing.s)
                            .padding(.vertical, DS.Spacing.xs)
                            .background(
                                Capsule().fill(isSelected ? Color.listSelection : Color.thumbnailPlaceholder)
                            )
                            .foregroundStyle(isSelected ? Color.textPrimary : Color.textSecondary)
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                }
            }
        }
        .scrollIndicators(.never)
    }

    /// The recipe the thumbnails start from: the current edit without the preset.
    private var baseRecipe: EditRecipe {
        session.recipe.removingLook()
    }

    private struct ThumbnailTrigger: Equatable {
        let source: ObjectIdentifier?
        let base: EditRecipe
    }

    private func refreshThumbnails() async {
        guard let source = session.source else { return }
        // Short pause so a burst of changes (e.g. undo several times) renders once.
        try? await Task.sleep(for: .milliseconds(150))
        guard !Task.isCancelled else { return }
        await session.presetThumbnails.update(source: source, base: baseRecipe, presets: BuiltInPresets.all)
    }
}

/// Square preset thumbnail with its name; the selected preset gets a 2 pt accent border
/// (DESIGN_GUIDELINES.md §4 `PresetTile`).
struct PresetTile: View {
    let title: String
    let image: CGImage?
    let isSelected: Bool
    let action: () -> Void

    @Environment(\.displayScale) private var displayScale

    var body: some View {
        Button(action: action) {
            VStack(spacing: DS.Spacing.xs) {
                Color.thumbnailPlaceholder
                    .aspectRatio(1, contentMode: .fit)
                    .overlay {
                        if let image {
                            Image(decorative: image, scale: displayScale)
                                .resizable()
                                .scaledToFill()
                        }
                    }
                    .clipShape(RoundedRectangle(cornerRadius: DS.Radius.thumbnail))
                    .overlay {
                        RoundedRectangle(cornerRadius: DS.Radius.thumbnail)
                            .strokeBorder(Color.accentColor, lineWidth: DS.Size.highlightStroke)
                            .opacity(isSelected ? 1 : 0)
                    }
                Text(title)
                    .font(.captionText)
                    .foregroundStyle(isSelected ? Color.textPrimary : Color.textSecondary)
                    .lineLimit(1)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// Intensity of the applied preset, 0–150 %, fixed below the presets grid.
struct PresetIntensityBar: View {
    @Bindable var session: EditorSession

    var body: some View {
        if let applied = session.intactPreset {
            VStack(spacing: 0) {
                Divider()
                AdjustmentSlider(
                    String(localized: "Intensity", bundle: .module),
                    value: Binding(get: { applied.intensity }, set: { session.setPresetIntensity($0) }),
                    in: LookReference.intensityRange, neutral: LookReference.defaultIntensity,
                    format: { $0.rounded().formatted(.number.precision(.fractionLength(0))) + " %" }
                ) { isEditing in
                    if isEditing {
                        session.beginInteraction()
                    } else {
                        session.endInteraction(actionName: String(localized: "Change Intensity", bundle: .module))
                    }
                }
                .padding(.horizontal, DS.Spacing.inspectorInset)
                .padding(.vertical, DS.Spacing.m)
            }
            .background(Color.panelBackground)
        }
    }
}

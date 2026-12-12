import DesignSystem
import EditModel
import SwiftUI

/// Presets tool (DESIGN_GUIDELINES.md §5): collections as chips, a two-column grid of live
/// thumbnails below. Clicking a preset applies it; the intensity slider sits fixed at the
/// bottom of the inspector (PresetIntensityBar).
/// "My Presets" holds the user's own presets; "Save Edit as Preset…" adds one.
// SPEC: Favorites, LUTs and .fotopreset import/export follow later in M4 (PRODUCT_SPEC.md §8, P1).
struct PresetsPanel: View {
    @Bindable var session: EditorSession
    /// Own preset waiting for the delete confirmation.
    @State private var presetToDelete: UserPreset?

    private let columns = [
        GridItem(.flexible(), spacing: DS.Spacing.s), GridItem(.flexible(), spacing: DS.Spacing.s),
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.m) {
            collectionChips
            Button {
                session.isSavePresetPresented = true
            } label: {
                Label(String(localized: "Save Edit as Preset…", bundle: .module), systemImage: "plus")
                    .font(.controlLabel)
            }
            .buttonStyle(.borderless)
            .disabled(session.source == nil)
            .help(String(localized: "Save the current edit as a preset of your own", bundle: .module))
            if session.presetCollection == .user, UserPresetLibrary.shared.presets.isEmpty {
                Text(
                    String(
                        localized: "No presets of your own yet. Edit a photo, then save the edit as a preset.",
                        bundle: .module)
                )
                .font(.captionText)
                .foregroundStyle(Color.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            }
            if session.appliedPresetID != nil, session.intactPreset == nil {
                Text(
                    String(localized: "Adjusted after applying. Choose a preset again to start over.", bundle: .module)
                )
                .font(.captionText)
                .foregroundStyle(Color.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            }
            LazyVGrid(columns: columns, spacing: DS.Spacing.m) {
                ForEach(session.presets(in: session.presetCollection)) { preset in
                    PresetTile(
                        title: preset.title, image: session.presetThumbnails.images[preset.id],
                        isSelected: session.appliedPresetID == preset.id
                    ) {
                        session.applyPreset(
                            preset, actionName: String(localized: "Apply Preset \(preset.title)", bundle: .module))
                    }
                    .contextMenu {
                        if let own = UserPresetLibrary.shared.preset(id: preset.id) {
                            Button(String(localized: "Delete Preset…", bundle: .module), role: .destructive) {
                                presetToDelete = own
                            }
                        }
                    }
                }
            }
        }
        .task(
            id: ThumbnailTrigger(
                source: session.source.map { ObjectIdentifier($0.image) }, base: baseRecipe,
                ownPresets: UserPresetLibrary.shared.presets)
        ) {
            await refreshThumbnails()
        }
        .sheet(isPresented: $session.isSavePresetPresented) {
            SavePresetSheet(session: session)
        }
        .confirmationDialog(
            String(localized: "Delete “\(presetToDelete?.title ?? "")”?", bundle: .module),
            isPresented: Binding(get: { presetToDelete != nil }, set: { if !$0 { presetToDelete = nil } })
        ) {
            Button(String(localized: "Delete Preset", bundle: .module), role: .destructive) {
                if let preset = presetToDelete { try? UserPresetLibrary.shared.delete(preset.id) }
                presetToDelete = nil
            }
        } message: {
            Text(String(localized: "Photos it was applied to keep their edit.", bundle: .module))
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
        session.recipe.removingLook(catalog: session.presetCatalog)
    }

    private struct ThumbnailTrigger: Equatable {
        let source: ObjectIdentifier?
        let base: EditRecipe
        let ownPresets: [UserPreset]
    }

    private func refreshThumbnails() async {
        guard let source = session.source else { return }
        // Short pause so a burst of changes (e.g. undo several times) renders once.
        try? await Task.sleep(for: .milliseconds(150))
        guard !Task.isCancelled else { return }
        await session.presetThumbnails.update(source: source, base: baseRecipe, presets: session.presetCatalog)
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
                // Fixed height, not `aspectRatio(1)`: the grid's height must not depend on its width,
                // or a classic scroll bar showing and hiding loops the layout (DS.Size.presetThumbnailHeight).
                Color.thumbnailPlaceholder
                    .frame(maxWidth: .infinity)
                    .frame(height: DS.Size.presetThumbnailHeight)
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

import DesignSystem
import EditModel
import SwiftUI

/// Saves the current edit as an own preset (PRODUCT_SPEC.md §8): a name and the groups it
/// contains. Return saves, Esc cancels.
struct SavePresetSheet: View {
    @Bindable var session: EditorSession

    @State private var title = UserPresetLibrary.shared.suggestedTitle()
    @State private var groups = UserPreset.defaultGroups
    @State private var errorMessage: String?
    @FocusState private var isTitleFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.l) {
            Text(String(localized: "Save Preset", bundle: .module))
                .font(.headline)

            TextField(String(localized: "Preset Name", bundle: .module), text: $title)
                .textFieldStyle(.roundedBorder)
                .focused($isTitleFocused)
                .accessibilityLabel(String(localized: "Preset Name", bundle: .module))

            VStack(alignment: .leading, spacing: DS.Spacing.s) {
                Text(String(localized: "Include", bundle: .module))
                    .font(.captionText)
                    .foregroundStyle(Color.textSecondary)
                ForEach(UserPreset.selectableGroups, id: \.self) { group in
                    Toggle(Self.title(of: group), isOn: binding(for: group))
                        .toggleStyle(.checkbox)
                }
                Text(
                    String(
                        localized: "Crop, rotation and masks belong to one photo and are not saved.", bundle: .module)
                )
                .font(.captionText)
                .foregroundStyle(Color.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            }

            if let errorMessage {
                Text(errorMessage)
                    .font(.captionText)
                    .foregroundStyle(Color.clipHighlights)
                    .fixedSize(horizontal: false, vertical: true)
            }

            HStack {
                Spacer()
                Button(String(localized: "Cancel", bundle: .module), role: .cancel) {
                    session.isSavePresetPresented = false
                }
                .keyboardShortcut(.cancelAction)
                Button(String(localized: "Save", bundle: .module), action: save)
                    .keyboardShortcut(.defaultAction)
                    .disabled(groups.isEmpty)
            }
        }
        .padding(DS.Spacing.xl)
        .frame(width: DS.Size.savePresetSheetWidth)
        .onAppear { isTitleFocused = true }
    }

    private func binding(for group: AdjustmentGroup) -> Binding<Bool> {
        Binding(
            get: { groups.contains(group) },
            set: { isOn in
                if isOn { groups.insert(group) } else { groups.remove(group) }
            })
    }

    private func save() {
        do {
            try session.saveUserPreset(title: title, groups: groups)
            session.isSavePresetPresented = false
        } catch {
            errorMessage = String(
                localized: "The preset could not be saved: \(error.localizedDescription)", bundle: .module)
        }
    }

    /// The tool's name for a group ("Light", "Color" …).
    static func title(of group: AdjustmentGroup) -> String {
        EditorTool.allCases.first { $0.adjustmentGroup == group }?.title ?? group.rawValue
    }
}

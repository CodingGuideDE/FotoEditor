import DesignSystem
import EditModel
import SwiftUI

/// Top of the inspector panel (DESIGN_GUIDELINES.md §2.1): the tool's name in large type with its
/// shortcut and one button that undoes everything done with this tool. No description below it
/// (user decision 2026-12-12); `EditorTool.summary` is only the tabs' accessibility hint.
/// It replaces the small section title the panels used to start with.
struct ToolHeader: View {
    @Bindable var session: EditorSession

    private var tool: EditorTool { session.selectedTool }

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.xs) {
            HStack(alignment: .firstTextBaseline, spacing: DS.Spacing.s) {
                Text(tool.title)
                    .font(.toolHeaderTitle)
                    .foregroundStyle(Color.textPrimary)
                Text(String(tool.shortcut).uppercased())
                    .font(.shortcutBadge)
                    .foregroundStyle(Color.textSecondary)
                    .padding(.horizontal, DS.Spacing.xs)
                    .overlay {
                        RoundedRectangle(cornerRadius: DS.Radius.small)
                            .strokeBorder(Color.shortcutBadgeStroke, lineWidth: DS.Size.shortcutBadgeStroke)
                    }
                    .help(String(localized: "Shortcut: \(String(tool.shortcut).uppercased())", bundle: .module))
                    .accessibilityLabel(
                        String(localized: "Shortcut: \(String(tool.shortcut).uppercased())", bundle: .module))
                Spacer(minLength: DS.Spacing.s)
                if let reset {
                    Button(reset.title, action: reset.action)
                        .buttonStyle(.plain)
                        .font(.sectionResetLabel)
                        .foregroundStyle(reset.isEnabled ? Color.accentColor : Color.textSecondary)
                        .disabled(!reset.isEnabled)
                        .help(reset.help)
                        .animation(DS.Motion.standard, value: reset.isEnabled)
                }
            }
        }
        .accessibilityElement(children: .contain)
    }

    private struct Reset {
        let title: String
        let help: String
        let isEnabled: Bool
        let action: () -> Void
    }

    /// What "Reset" means for the tool. Presets and masks say what they remove instead.
    private var reset: Reset? {
        let resetTitle = String(localized: "Reset", bundle: .module)
        let resetTool = String(localized: "Reset \(tool.title)", bundle: .module)
        switch tool {
        case .presets:
            let title = String(localized: "Remove Preset", bundle: .module)
            return Reset(
                title: title, help: title, isEnabled: session.recipe.look != nil,
                action: { session.removePreset(actionName: title) })
        case .masks:
            let title = String(localized: "Remove All Masks", bundle: .module)
            return Reset(
                title: title, help: title, isEnabled: !session.recipe.masks.isEmpty,
                action: { session.removeAllMasks(actionName: title) })
        case .crop:
            let help = String(localized: "Reset Crop", bundle: .module)
            return Reset(
                title: resetTitle, help: help, isEnabled: !session.recipe.isNeutral(.geometry),
                action: { session.reset(.geometry, actionName: help) })
        default:
            // Edits the selected mask while one is targeted (EditorSession+MaskTarget).
            guard let group = tool.adjustmentGroup else { return nil }
            return Reset(
                title: resetTitle, help: resetTool, isEnabled: !session.adjustments.isNeutral(group),
                action: { session.reset(group, actionName: resetTool) })
        }
    }
}

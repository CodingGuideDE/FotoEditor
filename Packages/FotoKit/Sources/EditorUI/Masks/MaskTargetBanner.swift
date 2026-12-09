import DesignSystem
import EditModel
import SwiftUI

/// Banner at the top of the inspector while the tool panels edit a mask instead of the whole
/// photo (EditorSession+MaskTarget). It sits where the user looks while moving sliders, says
/// which mask changes, and "Whole Photo" deselects it (like Esc), so the panels edit the photo
/// again. Complements the canvas badge (MaskTargetBadge).
struct MaskTargetBanner: View {
    @Bindable var session: EditorSession
    let mask: LocalAdjustmentMask

    var body: some View {
        HStack(spacing: DS.Spacing.s) {
            Image(systemName: MaskShape(mask)?.systemImage ?? EditorTool.masks.systemImage)
                .foregroundStyle(Color.modifiedIndicator)
                .frame(width: DS.Size.maskHandleHitArea)
            VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                Text(String(localized: "Editing \(mask.name)", bundle: .module))
                    .font(.controlLabel.weight(.semibold))
                    .lineLimit(1)
                Text(String(localized: "Changes apply only to this mask.", bundle: .module))
                    .font(.captionText)
                    .foregroundStyle(Color.textSecondary)
                    .lineLimit(1)
            }
            Spacer(minLength: DS.Spacing.s)
            Button(String(localized: "Whole Photo", bundle: .module)) {
                session.deselectMask()
            }
            .controlSize(.small)
            .help(String(localized: "Edit the Whole Photo (Esc)", bundle: .module))
            .accessibilityLabel(String(localized: "Edit the Whole Photo", bundle: .module))
        }
        .padding(.horizontal, DS.Spacing.s)
        .padding(.vertical, DS.Spacing.s)
        .background(
            RoundedRectangle(cornerRadius: DS.Radius.medium)
                .fill(Color.maskTargetBackground)
        )
        .overlay(
            RoundedRectangle(cornerRadius: DS.Radius.medium)
                .strokeBorder(Color.maskTargetBorder, lineWidth: 1)
        )
        .accessibilityElement(children: .contain)
    }
}

import DesignSystem
import EditModel
import SwiftUI

/// Capsule in the bottom-right corner of the canvas while a tool panel edits a mask instead of
/// the whole photo (EditorSession+MaskTarget): shows which mask, opens it in the mask tool, and
/// deselects it with the close button (or Esc), so the panels edit the photo again.
struct MaskTargetBadge: View {
    @Bindable var session: EditorSession
    let mask: LocalAdjustmentMask

    var body: some View {
        HStack(spacing: DS.Spacing.s) {
            Button {
                session.selectedTool = .masks
            } label: {
                HStack(spacing: DS.Spacing.xs) {
                    Image(systemName: EditorTool.masks.systemImage)
                        .foregroundStyle(Color.modifiedIndicator)
                    Text(String(localized: "Editing \(mask.name)", bundle: .module))
                        .font(.captionText.weight(.semibold))
                        .lineLimit(1)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(String(localized: "Changes apply only to this mask. Click to show it in Masks.", bundle: .module))

            Button {
                session.deselectMask()
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .foregroundStyle(Color.textSecondary)
                    .frame(width: DS.Size.pipetteButton, height: DS.Size.pipetteButton)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(String(localized: "Edit the Whole Photo (Esc)", bundle: .module))
            .accessibilityLabel(String(localized: "Edit the Whole Photo", bundle: .module))
        }
        .padding(.leading, DS.Spacing.m)
        .padding(.trailing, DS.Spacing.xs)
        .padding(.vertical, DS.Spacing.xs)
        .glassEffect(.regular, in: Capsule())
        .padding(DS.Spacing.l)
        .accessibilityElement(children: .contain)
    }
}

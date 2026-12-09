import AppKit
import DesignSystem
import EditModel
import SwiftUI

/// Mask tool (DESIGN_GUIDELINES.md §5): mask list with "Add Mask" on top, then the tools of the
/// selected mask (brush settings, feather), its options and its local adjustments.
struct MasksPanel: View {
    @Bindable var session: EditorSession

    private var title: String { EditorTool.masks.title }

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.m) {
            SectionHeader(
                title,
                isModified: !session.recipe.masks.isEmpty,
                resetLabel: String(localized: "Remove All Masks", bundle: .module)
            ) {
                session.removeAllMasks(actionName: String(localized: "Remove All Masks", bundle: .module))
            }

            addMenu

            if session.recipe.masks.isEmpty {
                Text(String(localized: "Add a mask to edit only part of the photo.", bundle: .module))
                    .font(.captionText)
                    .foregroundStyle(Color.textSecondary)
            } else {
                MaskList(session: session)
            }

            if let mask = session.selectedMask, let shape = MaskShape(mask) {
                Divider().padding(.vertical, DS.Spacing.xs)
                MaskShapeSettings(session: session, mask: mask, shape: shape)
                MaskOptions(session: session, mask: mask)
                Divider().padding(.vertical, DS.Spacing.xs)
                LocalAdjustmentSliders(session: session, mask: mask)
            }
        }
    }

    private var addMenu: some View {
        Menu {
            ForEach(MaskShape.detected) { shape in
                addButton(shape)
            }
            Divider()
            ForEach(MaskShape.drawn) { shape in
                addButton(shape)
            }
        } label: {
            Label(String(localized: "Add Mask", bundle: .module), systemImage: "plus")
        }
        .menuStyle(.button)
        .controlSize(.regular)
        .fixedSize()
    }

    private func addButton(_ shape: MaskShape) -> some View {
        Button {
            session.addMask(shape, actionName: String(localized: "Add Mask", bundle: .module))
        } label: {
            Label(shape.title, systemImage: shape.systemImage)
        }
    }
}

/// The masks of the photo, top to bottom. Click selects, clicking the selected mask again
/// deselects it (the tools edit the whole photo again); double-click or the context menu renames;
/// the eye switches a mask on and off.
struct MaskList: View {
    @Bindable var session: EditorSession

    var body: some View {
        VStack(spacing: DS.Spacing.xxs) {
            ForEach(session.recipe.masks) { mask in
                row(mask)
            }
        }
    }

    private func row(_ mask: LocalAdjustmentMask) -> some View {
        let isSelected = session.maskEditing.selectedMaskID == mask.id
        return HStack(spacing: DS.Spacing.s) {
            Image(systemName: MaskShape(mask)?.systemImage ?? "circle.dashed")
                .frame(width: DS.Size.maskHandleHitArea)
                .foregroundStyle(Color.textSecondary)
            if session.maskEditing.renamingMaskID == mask.id {
                MaskNameField(session: session, mask: mask)
            } else {
                Text(mask.name)
                    .font(.controlLabel)
                    .foregroundStyle(mask.isEnabled ? Color.textPrimary : Color.textSecondary)
                    .lineLimit(1)
                    .help(String(localized: "Double-click to rename", bundle: .module))
            }
            Spacer()
            Button {
                session.changeMask(mask.id, actionName: String(localized: "Show or Hide Mask", bundle: .module)) {
                    $0.isEnabled.toggle()
                }
            } label: {
                Image(systemName: mask.isEnabled ? "eye" : "eye.slash")
                    .frame(width: DS.Size.maskHandleHitArea, height: DS.Size.maskHandleHitArea)
            }
            .buttonStyle(.plain)
            .foregroundStyle(Color.textSecondary)
            .help(String(localized: "Show or Hide Mask", bundle: .module))
            .accessibilityLabel(String(localized: "Show or Hide Mask", bundle: .module))
        }
        .padding(.horizontal, DS.Spacing.s)
        .padding(.vertical, DS.Spacing.xs)
        .background(
            RoundedRectangle(cornerRadius: DS.Radius.medium)
                .fill(isSelected ? Color.listSelection : Color.clear)
        )
        .contentShape(Rectangle())
        // One tap handler for both: the first click selects at once (and shows the overlay), the
        // second click of a double-click starts renaming. A separate double-tap gesture would
        // delay every single click.
        .onTapGesture {
            if NSApp.currentEvent?.clickCount == 2 {
                // The first click of the double-click may have deselected the mask.
                session.selectMask(mask.id)
                session.beginRenamingMask(mask.id)
            } else if isSelected {
                session.deselectMask()
            } else {
                session.selectMask(mask.id)
            }
        }
        .contextMenu {
            Button(String(localized: "Rename Mask…", bundle: .module)) {
                session.selectMask(mask.id)
                session.beginRenamingMask(mask.id)
            }
            Button(String(localized: "Delete Mask", bundle: .module), role: .destructive) {
                session.deleteMask(mask.id, actionName: String(localized: "Delete Mask", bundle: .module))
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }
}

/// Inline name field of a mask row. Return or clicking elsewhere keeps the name, Esc discards it.
private struct MaskNameField: View {
    @Bindable var session: EditorSession
    let mask: LocalAdjustmentMask

    @State private var text = ""
    @FocusState private var isFocused: Bool
    /// Set once the field has ended (Return, Esc, focus lost), so it ends only once.
    @State private var hasEnded = false

    var body: some View {
        TextField(String(localized: "Mask Name", bundle: .module), text: $text)
            .textFieldStyle(.roundedBorder)
            .font(.controlLabel)
            .focused($isFocused)
            .onAppear {
                text = mask.name
                isFocused = true
            }
            .onSubmit(commit)
            .onExitCommand(perform: cancel)
            .onChange(of: isFocused) { _, focused in
                if !focused { commit() }
            }
            // Switching tools or closing the photo removes the field: keep what was typed.
            .onDisappear(perform: commit)
            .accessibilityLabel(String(localized: "Mask Name", bundle: .module))
    }

    private func commit() {
        guard !hasEnded else { return }
        hasEnded = true
        session.renameMask(mask.id, to: text, actionName: String(localized: "Rename Mask", bundle: .module))
    }

    private func cancel() {
        guard !hasEnded else { return }
        hasEnded = true
        session.cancelRenamingMask()
    }
}

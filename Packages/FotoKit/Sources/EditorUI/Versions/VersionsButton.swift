import DesignSystem
import EditModel
import SwiftUI

/// Toolbar button that opens the versions of the photo (DESIGN_GUIDELINES.md §5 "Versionen"):
/// switch between them, add one (copy of the current edit or from the original), rename, delete.
struct VersionsButton: View {
    @Bindable var session: EditorSession
    @State private var isPresented = false

    var body: some View {
        Button {
            isPresented.toggle()
        } label: {
            Label(
                String(localized: "Versions", bundle: .module),
                systemImage: session.versionSet.hasSeveral ? "square.stack.fill" : "square.stack")
        }
        .help(help)
        .popover(isPresented: $isPresented, arrowEdge: .bottom) {
            VersionsPopover(session: session)
        }
    }

    private var help: String {
        let count = session.versionSet.versions.count
        return count > 1
            ? String(localized: "Versions (\(count)) · ⌘D New Version", bundle: .module)
            : String(localized: "Versions · ⌘D New Version", bundle: .module)
    }
}

/// The list of versions with their actions.
struct VersionsPopover: View {
    @Bindable var session: EditorSession
    @State private var newName = ""
    @State private var pendingDeletion: EditVersion?

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.s) {
            Text(String(localized: "Versions", bundle: .module))
                .font(.headline)
            Text(String(localized: "Different edits of the same photo. The original stays unchanged.", bundle: .module))
                .font(.captionText)
                .foregroundStyle(Color.textSecondary)
                .fixedSize(horizontal: false, vertical: true)

            VStack(spacing: DS.Spacing.xxs) {
                ForEach(session.versionSet.versions) { version in
                    row(version)
                }
            }
            .padding(.vertical, DS.Spacing.xs)

            Divider()
            Button {
                session.addVersion(fromOriginal: false)
            } label: {
                Label(
                    String(localized: "New Version from Current Edit", bundle: .module),
                    systemImage: "plus.square.on.square")
            }
            Button {
                session.addVersion(fromOriginal: true)
            } label: {
                Label(String(localized: "New Version from Original", bundle: .module), systemImage: "photo")
            }
        }
        .buttonStyle(.borderless)
        .padding(DS.Spacing.l)
        .frame(width: DS.Size.versionsPopoverWidth)
        .alert(
            String(localized: "Rename Version", bundle: .module),
            isPresented: Binding(
                get: { session.renamingVersionID != nil }, set: { if !$0 { session.renamingVersionID = nil } })
        ) {
            TextField(String(localized: "Name", bundle: .module), text: $newName)
            Button(String(localized: "Rename", bundle: .module)) {
                if let id = session.renamingVersionID { session.renameVersion(id, to: newName) }
                session.renamingVersionID = nil
            }
            Button(String(localized: "Cancel", bundle: .module), role: .cancel) { session.renamingVersionID = nil }
        }
        .confirmationDialog(
            String(localized: "Delete “\(pendingDeletion?.name ?? "")”?", bundle: .module),
            isPresented: Binding(get: { pendingDeletion != nil }, set: { if !$0 { pendingDeletion = nil } }),
            titleVisibility: .visible
        ) {
            Button(String(localized: "Delete Version", bundle: .module), role: .destructive) {
                if let version = pendingDeletion { session.deleteVersion(version.id) }
                pendingDeletion = nil
            }
        } message: {
            Text(String(localized: "Its edit is lost. The original and the other versions stay.", bundle: .module))
        }
    }

    private func row(_ version: EditVersion) -> some View {
        let isActive = version.id == session.activeVersionID
        return HStack(spacing: DS.Spacing.s) {
            Image(systemName: "checkmark")
                .font(.captionText.weight(.semibold))
                .foregroundStyle(Color.accentColor)
                .opacity(isActive ? 1 : 0)
                .accessibilityHidden(true)
            Text(version.name)
                .font(isActive ? .controlLabel.weight(.semibold) : .controlLabel)
                .lineLimit(1)
                .truncationMode(.middle)
            Spacer(minLength: DS.Spacing.s)
            Menu {
                Button(String(localized: "Rename…", bundle: .module)) { beginRenaming(version) }
                Button(String(localized: "Delete…", bundle: .module), role: .destructive) { pendingDeletion = version }
                    .disabled(!session.versionSet.hasSeveral)
            } label: {
                Image(systemName: "ellipsis.circle")
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .help(String(localized: "More", bundle: .module))
        }
        .padding(.horizontal, DS.Spacing.s)
        .padding(.vertical, DS.Spacing.xs)
        .background(
            RoundedRectangle(cornerRadius: DS.Radius.small).fill(isActive ? Color.listSelection : Color.clear)
        )
        .contentShape(Rectangle())
        .onTapGesture { session.selectVersion(version.id) }
        .contextMenu {
            Button(String(localized: "Rename…", bundle: .module)) { beginRenaming(version) }
            Button(String(localized: "Delete…", bundle: .module), role: .destructive) { pendingDeletion = version }
                .disabled(!session.versionSet.hasSeveral)
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isActive ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction(named: String(localized: "Rename…", bundle: .module)) { beginRenaming(version) }
    }

    private func beginRenaming(_ version: EditVersion) {
        newName = version.name
        session.renamingVersionID = version.id
    }
}

import DesignSystem
import SwiftUI

/// Shown when the catalog has no photos yet (DESIGN_GUIDELINES.md §2.2).
struct LibraryEmptyView: View {
    let onImport: () -> Void

    var body: some View {
        EmptyStateView(
            systemImage: "photo.on.rectangle.angled",
            title: String(localized: "Import Photos", bundle: .module),
            message: String(
                localized: "JPEG, HEIC, PNG, TIFF, RAW and more – or drag files and folders here.", bundle: .module)
        ) {
            Button(action: onImport) {
                Text(String(localized: "Import Photos…", bundle: .module))
                    .padding(.horizontal, DS.Spacing.s)
            }
            .buttonStyle(.glassProminent)
            .controlSize(.large)
            .keyboardShortcut(.defaultAction)
        }
    }
}

#Preview {
    LibraryEmptyView {}
        .frame(width: 900, height: 600)
        .background(Color.canvasBackground)
        .preferredColorScheme(.dark)
}

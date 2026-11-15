import DesignSystem
import SwiftUI

/// Empty state shown when no photo is open. Replaced by the library grid in M2.
public struct WelcomeView: View {
    private let isDropTargeted: Bool
    private let onOpen: () -> Void

    public init(isDropTargeted: Bool = false, onOpen: @escaping () -> Void) {
        self.isDropTargeted = isDropTargeted
        self.onOpen = onOpen
    }

    public var body: some View {
        ZStack {
            Color.canvasBackground
            EmptyStateView(
                systemImage: "photo.on.rectangle.angled",
                title: String(localized: "Open a Photo", bundle: .module),
                message: String(localized: "JPEG, HEIC, PNG, TIFF, RAW and more – or drag a file here.", bundle: .module)
            ) {
                Button(action: onOpen) {
                    Text(String(localized: "Open Photo…", bundle: .module))
                        .padding(.horizontal, DS.Spacing.s)
                }
                .buttonStyle(.glassProminent)
                .controlSize(.large)
                .keyboardShortcut(.defaultAction)
            }
            if isDropTargeted {
                RoundedRectangle(cornerRadius: DS.Radius.large)
                    .strokeBorder(Color.accentColor, style: StrokeStyle(lineWidth: 2, dash: [8, 6]))
                    .padding(DS.Spacing.xl)
                    .transition(.opacity)
            }
        }
        .animation(DS.Motion.standard, value: isDropTargeted)
        .preferredColorScheme(.dark)
    }
}

#Preview {
    WelcomeView {}
        .frame(width: 900, height: 600)
}

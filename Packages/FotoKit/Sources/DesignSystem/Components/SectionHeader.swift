import SwiftUI

/// Uppercase section title with a reset button that appears when the section is modified.
public struct SectionHeader: View {
    private let title: String
    private let isModified: Bool
    private let resetLabel: String
    private let onReset: () -> Void

    public init(_ title: String, isModified: Bool, resetLabel: String, onReset: @escaping () -> Void) {
        self.title = title
        self.isModified = isModified
        self.resetLabel = resetLabel
        self.onReset = onReset
    }

    public var body: some View {
        HStack {
            Text(title.uppercased())
                .font(.sectionHeader)
                .tracking(0.5)
                .foregroundStyle(Color.textSecondary)
            Spacer()
            Button(action: onReset) {
                Image(systemName: "arrow.counterclockwise")
                    .font(.system(size: 11, weight: .semibold))
            }
            .buttonStyle(.plain)
            .foregroundStyle(Color.textSecondary)
            .opacity(isModified ? 1 : 0)
            .disabled(!isModified)
            .help(resetLabel)
            .accessibilityLabel(resetLabel)
        }
        .frame(minHeight: 20)
    }
}

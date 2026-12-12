import SwiftUI

/// Uppercase section title with a labelled reset button ("Reset Light") that appears when the
/// section is modified.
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
            // A labelled button: a bare arrow icon wasn't recognised as "reset".
            Button(action: onReset) {
                Label(resetLabel, systemImage: "arrow.counterclockwise")
                    .font(.sectionResetLabel)
                    .lineLimit(1)
            }
            .buttonStyle(.plain)
            .foregroundStyle(Color.accentColor)
            .opacity(isModified ? 1 : 0)
            .disabled(!isModified)
            .help(resetLabel)
            .animation(DS.Motion.standard, value: isModified)
        }
        .frame(minHeight: 20)
    }
}

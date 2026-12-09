import SwiftUI

/// Compact, single-choice chip, e.g. the aspect ratios in the crop panel or preset
/// collections (DESIGN_GUIDELINES.md §5).
public struct SelectableChip: View {
    private let title: String
    private let isSelected: Bool
    private let isModified: Bool
    private let action: () -> Void

    @State private var isHovered = false

    /// - Parameter isModified: Shows a small dot in the corner, e.g. for a color wheel with an effect.
    public init(_ title: String, isSelected: Bool, isModified: Bool = false, action: @escaping () -> Void) {
        self.title = title
        self.isSelected = isSelected
        self.isModified = isModified
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            Text(title)
                .font(.controlLabel.monospacedDigit())
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .padding(.horizontal, DS.Spacing.xs)
                .foregroundStyle(isSelected ? Color.accentColor : (isHovered ? Color.textPrimary : Color.textSecondary))
                .frame(maxWidth: .infinity, minHeight: DS.Size.chipHeight)
                .background {
                    RoundedRectangle(cornerRadius: DS.Radius.medium)
                        .fill(isSelected ? Color.chipSelectedBackground : Color.chipBackground)
                }
                .overlay(alignment: .topTrailing) {
                    if isModified {
                        Circle()
                            .fill(Color.modifiedIndicator)
                            .frame(width: DS.Size.modifiedDot, height: DS.Size.modifiedDot)
                            .padding(DS.Spacing.xs)
                    }
                }
                .contentShape(RoundedRectangle(cornerRadius: DS.Radius.medium))
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

#Preview {
    HStack {
        SelectableChip("Free", isSelected: true) {}
        SelectableChip("1:1", isSelected: false) {}
        SelectableChip("16:9", isSelected: false) {}
    }
    .padding()
    .frame(width: 300)
}

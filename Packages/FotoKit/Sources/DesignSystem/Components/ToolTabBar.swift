import SwiftUI

/// One entry in the `ToolTabBar`.
public struct ToolTabItem<ID: Hashable>: Identifiable {
    public let id: ID
    public let title: String
    public let systemImage: String
    /// Shown in the tooltip, e.g. "3".
    public let shortcutHint: String?
    public let isModified: Bool

    public init(id: ID, title: String, systemImage: String, shortcutHint: String? = nil, isModified: Bool = false) {
        self.id = id
        self.title = title
        self.systemImage = systemImage
        self.shortcutHint = shortcutHint
        self.isModified = isModified
    }
}

/// Icon-only tab bar at the top of the inspector (DESIGN_GUIDELINES.md §4.2).
/// Wraps into two rows when there are more than eight tools.
public struct ToolTabBar<ID: Hashable>: View {
    private let items: [ToolTabItem<ID>]
    @Binding private var selection: ID

    public init(items: [ToolTabItem<ID>], selection: Binding<ID>) {
        self.items = items
        self._selection = selection
    }

    private var columns: [GridItem] {
        let count = items.count <= 8 ? items.count : Int((Double(items.count) / 2).rounded(.up))
        return Array(repeating: GridItem(.flexible(), spacing: DS.Spacing.xxs), count: max(count, 1))
    }

    public var body: some View {
        LazyVGrid(columns: columns, spacing: DS.Spacing.xs) {
            ForEach(items) { item in
                ToolTabButton(item: item, isSelected: item.id == selection) {
                    withAnimation(DS.Motion.standard) { selection = item.id }
                }
            }
        }
    }
}

private struct ToolTabButton<ID: Hashable>: View {
    let item: ToolTabItem<ID>
    let isSelected: Bool
    let action: () -> Void

    @State private var isHovered = false

    private var tooltip: String {
        guard let hint = item.shortcutHint else { return item.title }
        return "\(item.title) – \(hint)"
    }

    var body: some View {
        Button(action: action) {
            Image(systemName: item.systemImage)
                .font(.system(size: 15, weight: .regular))
                .foregroundStyle(isSelected ? Color.accentColor : (isHovered ? Color.textPrimary : Color.textSecondary))
                .frame(maxWidth: .infinity, minHeight: DS.Size.toolTabHitArea)
                .background {
                    RoundedRectangle(cornerRadius: DS.Radius.medium)
                        .fill(isSelected ? Color.white.opacity(0.08) : .clear)
                }
                .overlay(alignment: .bottom) {
                    if item.isModified {
                        Circle()
                            .fill(Color.modifiedIndicator)
                            .frame(width: DS.Size.modifiedDot, height: DS.Size.modifiedDot)
                            .offset(y: -1)
                    }
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .help(tooltip)
        .accessibilityLabel(item.title)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

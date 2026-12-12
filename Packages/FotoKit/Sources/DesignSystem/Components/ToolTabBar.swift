import SwiftUI

/// One entry in the `ToolTabBar`.
public struct ToolTabItem<ID: Hashable>: Identifiable {
    public let id: ID
    public let title: String
    public let systemImage: String
    /// Shown in the tooltip, e.g. "3".
    public let shortcutHint: String?
    public let isModified: Bool
    /// One sentence on what the tool does; shown below the tabs.
    public let summary: String?

    public init(
        id: ID, title: String, systemImage: String, shortcutHint: String? = nil, isModified: Bool = false,
        summary: String? = nil
    ) {
        self.id = id
        self.title = title
        self.systemImage = systemImage
        self.shortcutHint = shortcutHint
        self.isModified = isModified
        self.summary = summary
    }
}

/// Tab bar at the top of the inspector (DESIGN_GUIDELINES.md §4.2): every tool shows its icon
/// and its name, five per row. Optionally one line below the tabs says what the selected tool
/// does; while the pointer rests on another tab, it describes that one instead.
public struct ToolTabBar<ID: Hashable>: View {
    private let items: [ToolTabItem<ID>]
    @Binding private var selection: ID
    private let showsDescription: Bool
    @State private var hoveredID: ID?

    /// - Parameter showsDescription: Show the line on what a tool does below the tabs. Off where
    ///   the screen shows it elsewhere (the editor's tool header).
    public init(items: [ToolTabItem<ID>], selection: Binding<ID>, showsDescription: Bool = true) {
        self.items = items
        self._selection = selection
        self.showsDescription = showsDescription
    }

    private var columns: [GridItem] {
        let perRow = DS.Size.toolTabsPerRow
        let count = items.count <= perRow ? items.count : Int((Double(items.count) / 2).rounded(.up))
        return Array(repeating: GridItem(.flexible(), spacing: DS.Spacing.toolTabColumnGap), count: max(count, 1))
    }

    /// The tool the line below the tabs describes.
    private var describedItem: ToolTabItem<ID>? {
        let id = hoveredID ?? selection
        return items.first { $0.id == id }
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.m) {
            LazyVGrid(columns: columns, spacing: DS.Spacing.toolTabRowGap) {
                ForEach(items) { item in
                    ToolTabButton(item: item, isSelected: item.id == selection) {
                        withAnimation(DS.Motion.standard) { selection = item.id }
                    } onHover: { isHovered in
                        if isHovered {
                            hoveredID = item.id
                        } else if hoveredID == item.id {
                            hoveredID = nil
                        }
                    }
                }
            }
            if showsDescription, let describedItem, let summary = describedItem.summary {
                description(of: describedItem, summary: summary)
            }
        }
    }

    /// "Brightness, contrast, …" for the selected tool; "Curves: …" while hovering another one.
    private func description(of item: ToolTabItem<ID>, summary: String) -> some View {
        Group {
            if item.id == selection {
                Text(summary)
            } else {
                Text("\(Text(item.title).fontWeight(.semibold)): \(summary)")
            }
        }
        .font(.captionText)
        .foregroundStyle(Color.textSecondary)
        .lineLimit(2, reservesSpace: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        // Lines up with the panel text below (`inspectorInset`), not with the tab pills.
        .padding(.horizontal, DS.Spacing.inspectorInset - DS.Spacing.toolTabBarInset)
        .contentTransition(.opacity)
        .animation(DS.Motion.standard, value: item.id)
    }
}

private struct ToolTabButton<ID: Hashable>: View {
    let item: ToolTabItem<ID>
    let isSelected: Bool
    let action: () -> Void
    let onHover: (Bool) -> Void

    @State private var isHovered = false

    private var tooltip: String {
        guard let hint = item.shortcutHint else { return item.title }
        return "\(item.title) – \(hint)"
    }

    private var foreground: Color {
        isSelected ? Color.accentColor : (isHovered ? Color.textPrimary : Color.textSecondary)
    }

    var body: some View {
        Button(action: action) {
            VStack(spacing: DS.Spacing.toolTabIconLabelGap) {
                Image(systemName: item.systemImage)
                    .font(.toolTabIcon)
                Text(item.title)
                    .font(.toolTabLabel)
                    .lineLimit(1)
                    .minimumScaleFactor(DS.Motion.toolTabLabelMinimumScale)
            }
            .foregroundStyle(foreground)
            .frame(maxWidth: .infinity, minHeight: DS.Size.toolTabLabeledHeight)
            .background {
                RoundedRectangle(cornerRadius: DS.Radius.medium)
                    .fill(isSelected ? Color.toolTabSelectedFill : (isHovered ? Color.toolTabHoverFill : .clear))
            }
            // Something is changed in this tool.
            .overlay(alignment: .topTrailing) {
                if item.isModified {
                    Circle()
                        .fill(Color.modifiedIndicator)
                        .frame(width: DS.Size.modifiedDot, height: DS.Size.modifiedDot)
                        .padding(DS.Spacing.xs)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            isHovered = hovering
            onHover(hovering)
        }
        .help(tooltip)
        .accessibilityLabel(item.title)
        .accessibilityHint(item.summary ?? "")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

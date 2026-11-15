import DesignSystem
import SwiftUI

/// Right-hand inspector: tool tab bar on top, the selected tool's panel below.
struct InspectorView: View {
    @Bindable var session: EditorSession

    private var tabItems: [ToolTabItem<EditorTool>] {
        EditorTool.allCases.map { tool in
            ToolTabItem(
                id: tool,
                title: tool.title,
                systemImage: tool.systemImage,
                shortcutHint: String(tool.shortcut).uppercased(),
                isModified: session.isModified(tool)
            )
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            ToolTabBar(items: tabItems, selection: $session.selectedTool)
                .padding(.horizontal, DS.Spacing.m)
                .padding(.vertical, DS.Spacing.s)
            Divider()
            ScrollView {
                panel
                    .padding(.horizontal, DS.Spacing.l)
                    .padding(.vertical, DS.Spacing.l)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollIndicators(.automatic)
            .id(session.selectedTool)  // reset scroll position per tool
            .transition(.opacity)
        }
        .frame(width: DS.Size.inspectorWidth)
        .background(Color.panelBackground)
    }

    @ViewBuilder
    private var panel: some View {
        let tool = session.selectedTool
        if let group = tool.adjustmentGroup {
            AdjustmentPanel(group: group, title: tool.title, session: session)
        } else {
            ComingSoonPanel(tool: tool)
        }
    }
}

/// Placeholder for tools that are planned but not built yet.
struct ComingSoonPanel: View {
    let tool: EditorTool

    var body: some View {
        VStack(spacing: DS.Spacing.m) {
            Image(systemName: tool.systemImage)
                .font(.system(size: 32, weight: .light))
                .foregroundStyle(Color.textSecondary)
            Text(tool.title)
                .font(.headline)
            Text(String(localized: "Coming in a later version.", bundle: .module))
                .font(.captionText)
                .foregroundStyle(Color.textSecondary)
            if let milestone = tool.plannedMilestone {
                Text(milestone)
                    .font(.captionText.monospaced())
                    .foregroundStyle(Color.textSecondary.opacity(0.6))
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.top, DS.Spacing.xl)
    }
}

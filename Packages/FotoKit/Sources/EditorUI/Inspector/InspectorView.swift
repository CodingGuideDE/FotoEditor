import DesignSystem
import SwiftUI

/// Right-hand inspector: tool tab bar on top, the selected tool's panel below, the histogram at
/// the bottom. While the panels edit a mask, a banner below the tab bar says so.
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
            if let mask = session.targetMask {
                MaskTargetBanner(session: session, mask: mask)
                    .padding(.horizontal, DS.Spacing.m)
                    .padding(.top, DS.Spacing.s)
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
            ScrollView {
                panel
                    .padding(.horizontal, DS.Spacing.inspectorInset)
                    .padding(.vertical, DS.Spacing.l)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollIndicators(.automatic)
            // DESIGN_GUIDELINES.md §5: the preset intensity stays fixed below the scrolling grid.
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if session.selectedTool == .presets, session.intactPreset != nil {
                    PresetIntensityBar(session: session)
                }
            }
            .id(session.selectedTool)  // reset scroll position per tool
            .transition(.opacity)
            Divider()
            HistogramSection(session: session)
        }
        // Recomputed whenever the photo, the edit or the before/after view changes (throttled).
        .onChange(of: session.histogramInput, initial: true) { session.updateHistogram() }
        .animation(DS.Motion.standard, value: session.targetMaskID)
        .frame(width: DS.Size.inspectorWidth)
        .background(Color.panelBackground)
    }

    @ViewBuilder
    private var panel: some View {
        let tool = session.selectedTool
        if tool == .presets {
            PresetsPanel(session: session)
        } else if tool == .crop {
            CropPanel(session: session)
        } else if tool == .color {
            ColorPanel(session: session)
        } else if tool == .colorGrading {
            ColorGradingPanel(session: session)
        } else if tool == .hsl {
            HSLPanel(session: session)
        } else if tool == .curves {
            CurvesPanel(session: session)
        } else if tool == .masks {
            MasksPanel(session: session)
        } else if tool == .detail {
            DetailPanel(session: session)
        } else if tool == .effects {
            EffectsPanel(session: session)
        } else if let group = tool.adjustmentGroup {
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

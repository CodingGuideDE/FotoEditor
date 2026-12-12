import DesignSystem
import SwiftUI

/// Right-hand inspector: histogram on top, then the tool tabs, then the selected tool's header
/// (name, shortcut, what it does, reset) and panel. While the panels edit a mask, a banner below
/// the tab bar says so.
struct InspectorView: View {
    @Bindable var session: EditorSession

    private var tabItems: [ToolTabItem<EditorTool>] {
        EditorTool.allCases.map { tool in
            ToolTabItem(
                id: tool,
                title: tool.title,
                systemImage: tool.systemImage,
                shortcutHint: String(tool.shortcut).uppercased(),
                isModified: session.isModified(tool),
                summary: tool.summary
            )
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            // On top, where the eye already is while adjusting (DESIGN_GUIDELINES.md §2.1).
            HistogramSection(session: session)
            Divider()
            ToolTabBar(items: tabItems, selection: $session.selectedTool, showsDescription: false)
                .padding(.horizontal, DS.Spacing.toolTabBarInset)
                .padding(.vertical, DS.Spacing.m)
            Divider()
            if let mask = session.targetMask {
                MaskTargetBanner(session: session, mask: mask)
                    .padding(.horizontal, DS.Spacing.m)
                    .padding(.top, DS.Spacing.s)
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
            ScrollView {
                VStack(alignment: .leading, spacing: DS.Spacing.l) {
                    ToolHeader(session: session)
                    panel
                    if session.selectedTool.usesSliders {
                        sliderHint
                            .padding(.top, DS.Spacing.s)
                    }
                }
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
        }
        // Recomputed whenever the photo, the edit or the before/after view changes (throttled).
        .onChange(of: session.histogramInput, initial: true) { session.updateHistogram() }
        .animation(DS.Motion.standard, value: session.targetMaskID)
        .frame(width: DS.Size.inspectorWidth)
        .background(Color.panelBackground)
    }

    /// How sliders work beyond dragging; otherwise only found by accident (DESIGN_GUIDELINES.md §4.1).
    private var sliderHint: some View {
        Label {
            Text(
                String(
                    localized: "Double-click a slider to reset it. Hold ⌥ while dragging for fine steps.",
                    bundle: .module))
        } icon: {
            Image(systemName: "lightbulb")
        }
        .font(.captionText)
        .foregroundStyle(Color.textSecondary)
        .fixedSize(horizontal: false, vertical: true)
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
            AdjustmentPanel(group: group, session: session)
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

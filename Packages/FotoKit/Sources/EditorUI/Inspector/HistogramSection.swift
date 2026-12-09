import DesignSystem
import SwiftUI

/// Histogram at the bottom of the inspector (DESIGN_GUIDELINES.md §2.1): stays visible while
/// the panel above scrolls and can be collapsed with its header.
struct HistogramSection: View {
    @Bindable var session: EditorSession

    @AppStorage("histogramExpanded") private var isExpanded = true
    @AppStorage("histogramMode") private var mode = HistogramView.Mode.rgb

    var body: some View {
        let state = session.histogramState
        VStack(spacing: DS.Spacing.s) {
            Button {
                withAnimation(DS.Motion.standard) { isExpanded.toggle() }
            } label: {
                HStack {
                    Text(String(localized: "Histogram", bundle: .module).uppercased())
                        .font(.sectionHeader)
                        .tracking(0.5)
                    Spacer()
                    Image(systemName: "chevron.down")
                        .font(.system(size: 10, weight: .semibold))
                        .rotationEffect(.degrees(isExpanded ? 0 : -90))
                }
                .foregroundStyle(Color.textSecondary)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(String(localized: "Histogram", bundle: .module))
            .accessibilityValue(
                isExpanded
                    ? String(localized: "Expanded", bundle: .module) : String(localized: "Collapsed", bundle: .module))

            if isExpanded {
                HistogramView(
                    bins: state.histogram?.bins(), mode: $mode,
                    shadowsClipped: state.histogram?.shadowsClipped ?? false,
                    highlightsClipped: state.histogram?.highlightsClipped ?? false,
                    isShowingClipping: state.isShowingClipping, labels: Self.labels,
                    onToggleClipping: { session.toggleClippingOverlay() }
                )
                .transition(.opacity)
            }
        }
        .padding(.horizontal, DS.Spacing.inspectorInset)
        .padding(.vertical, DS.Spacing.m)
    }

    private static var labels: HistogramView.Labels {
        HistogramView.Labels(
            histogram: String(localized: "Histogram", bundle: .module),
            switchMode: String(localized: "Click to switch between RGB and luminance", bundle: .module),
            shadowsClipped: String(localized: "Clipped Shadows", bundle: .module),
            highlightsClipped: String(localized: "Clipped Highlights", bundle: .module),
            toggleClipping: String(localized: "Show Clipping (J)", bundle: .module))
    }
}

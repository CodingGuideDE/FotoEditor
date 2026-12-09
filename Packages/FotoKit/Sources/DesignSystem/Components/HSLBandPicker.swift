import SwiftUI

/// One selectable color range in `HSLBandPicker`.
public struct HSLBandItem<ID: Hashable>: Identifiable {
    public let id: ID
    public let title: String
    public let color: Color
    public let isModified: Bool

    public init(id: ID, title: String, color: Color, isModified: Bool) {
        self.id = id
        self.title = title
        self.color = color
        self.isModified = isModified
    }
}

/// Eight colored circles to choose an HSL band (DESIGN_GUIDELINES.md §4.3). The selected band
/// has a ring; modified bands show a dot below. Names are shown as tooltip and to VoiceOver,
/// so the color is never the only cue (§8).
public struct HSLBandPicker<ID: Hashable>: View {
    private let items: [HSLBandItem<ID>]
    @Binding private var selection: ID
    private let fillsWidth: Bool

    /// - Parameter fillsWidth: `true` spreads the swatches over the full width (the eight bands);
    ///   `false` packs them from the leading edge (e.g. picked colors next to a pipette button).
    public init(items: [HSLBandItem<ID>], selection: Binding<ID>, fillsWidth: Bool = true) {
        self.items = items
        self._selection = selection
        self.fillsWidth = fillsWidth
    }

    public var body: some View {
        HStack(spacing: fillsWidth ? 0 : DS.Spacing.s) {
            ForEach(items) { item in
                Button {
                    selection = item.id
                } label: {
                    VStack(spacing: DS.Spacing.xs) {
                        Circle()
                            .fill(item.color)
                            .frame(width: DS.Size.hslSwatch, height: DS.Size.hslSwatch)
                            .padding(DS.Spacing.xxs)
                            .overlay(
                                Circle()
                                    .strokeBorder(Color.accentColor, lineWidth: DS.Size.highlightStroke)
                                    .opacity(selection == item.id ? 1 : 0)
                            )
                        Circle()
                            .fill(Color.modifiedIndicator)
                            .frame(width: DS.Size.modifiedDot, height: DS.Size.modifiedDot)
                            .opacity(item.isModified ? 1 : 0)
                    }
                    .frame(maxWidth: fillsWidth ? .infinity : nil)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(item.title)
                .accessibilityLabel(item.title)
                .accessibilityAddTraits(selection == item.id ? .isSelected : [])
            }
        }
        .animation(DS.Motion.standard, value: selection)
    }
}

import SwiftUI

/// Histogram plot (DESIGN_GUIDELINES.md §4): the RGB channels added on top of each other, or
/// luminance only. A click on the plot switches between the two; the triangles in the top
/// corners light up when shadows (left) or highlights (right) are clipped, and a click on one
/// toggles the clipping overlay on the photo.
///
/// The component knows nothing about rendering: it gets bin heights already normalized to 0…1.
public struct HistogramView: View {
    public enum Mode: String, Sendable {
        case rgb
        case luminance
    }

    /// Bin heights, 0…1, the same number of bins for every channel.
    public struct Bins: Equatable, Sendable {
        public var red: [Double]
        public var green: [Double]
        public var blue: [Double]
        public var luminance: [Double]

        public init(red: [Double], green: [Double], blue: [Double], luminance: [Double]) {
            self.red = red
            self.green = green
            self.blue = blue
            self.luminance = luminance
        }
    }

    /// Labels for VoiceOver and tooltips; DesignSystem has no strings of its own.
    public struct Labels: Sendable {
        public var histogram: String
        public var switchMode: String
        public var shadowsClipped: String
        public var highlightsClipped: String
        public var toggleClipping: String

        public init(
            histogram: String, switchMode: String, shadowsClipped: String, highlightsClipped: String,
            toggleClipping: String
        ) {
            self.histogram = histogram
            self.switchMode = switchMode
            self.shadowsClipped = shadowsClipped
            self.highlightsClipped = highlightsClipped
            self.toggleClipping = toggleClipping
        }
    }

    private let bins: Bins?
    @Binding private var mode: Mode
    private let shadowsClipped: Bool
    private let highlightsClipped: Bool
    private let isShowingClipping: Bool
    private let labels: Labels
    private let onToggleClipping: () -> Void

    /// - Parameter bins: `nil` while the first histogram is computed (draws the empty frame).
    public init(
        bins: Bins?, mode: Binding<Mode>, shadowsClipped: Bool, highlightsClipped: Bool, isShowingClipping: Bool,
        labels: Labels, onToggleClipping: @escaping () -> Void
    ) {
        self.bins = bins
        self._mode = mode
        self.shadowsClipped = shadowsClipped
        self.highlightsClipped = highlightsClipped
        self.isShowingClipping = isShowingClipping
        self.labels = labels
        self.onToggleClipping = onToggleClipping
    }

    public var body: some View {
        Canvas { context, size in
            draw(in: &context, size: size)
        }
        .frame(height: DS.Size.histogramHeight)
        .background(Color.curveBackground, in: RoundedRectangle(cornerRadius: DS.Radius.small))
        .clipShape(RoundedRectangle(cornerRadius: DS.Radius.small))
        .contentShape(Rectangle())
        .onTapGesture { mode = mode == .rgb ? .luminance : .rgb }
        .help(labels.switchMode)
        .overlay(alignment: .topLeading) { indicator(isClipped: shadowsClipped, color: .clipShadows, leading: true) }
        .overlay(alignment: .topTrailing) {
            indicator(isClipped: highlightsClipped, color: .clipHighlights, leading: false)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(labels.histogram)
    }

    // MARK: Clipping indicators

    private func indicator(isClipped: Bool, color: Color, leading: Bool) -> some View {
        Button(action: onToggleClipping) {
            ClippingTriangle(pointsLeft: leading)
                .fill(isClipped ? color : Color.clippingIndicatorIdle)
                .overlay {
                    // Outline while the overlay is shown on the photo.
                    if isShowingClipping {
                        ClippingTriangle(pointsLeft: leading).stroke(Color.textPrimary, lineWidth: 1)
                    }
                }
                .frame(width: DS.Size.clippingIndicator, height: DS.Size.clippingIndicator)
                .padding(DS.Spacing.xs)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(labels.toggleClipping)
        .accessibilityLabel(leading ? labels.shadowsClipped : labels.highlightsClipped)
        .accessibilityValue(Text(isClipped ? "⚠︎" : ""))
        .accessibilityAddTraits(isShowingClipping ? .isSelected : [])
    }

    // MARK: Drawing

    private func draw(in context: inout GraphicsContext, size: CGSize) {
        guard let bins else { return }
        switch mode {
        case .rgb:
            context.blendMode = .plusLighter
            context.fill(Self.area(bins.red, size: size), with: .color(.histogramRed))
            context.fill(Self.area(bins.green, size: size), with: .color(.histogramGreen))
            context.fill(Self.area(bins.blue, size: size), with: .color(.histogramBlue))
        case .luminance:
            context.fill(Self.area(bins.luminance, size: size), with: .color(.histogramLuminance))
        }
    }

    /// Filled area under `values` (0…1) across the full width.
    static func area(_ values: [Double], size: CGSize) -> Path {
        var path = Path()
        guard values.count > 1 else { return path }
        path.move(to: CGPoint(x: 0, y: size.height))
        for (index, value) in values.enumerated() {
            let x = CGFloat(index) / CGFloat(values.count - 1) * size.width
            path.addLine(to: CGPoint(x: x, y: (1 - min(max(value, 0), 1)) * size.height))
        }
        path.addLine(to: CGPoint(x: size.width, y: size.height))
        path.closeSubpath()
        return path
    }
}

/// Right-angled triangle in a corner: the right angle sits in the top-left (`pointsLeft`) or
/// top-right corner, like the clipping warnings in other editors.
private struct ClippingTriangle: Shape {
    let pointsLeft: Bool

    func path(in rect: CGRect) -> Path {
        var path = Path()
        if pointsLeft {
            path.move(to: CGPoint(x: rect.minX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        } else {
            path.move(to: CGPoint(x: rect.maxX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
            path.addLine(to: CGPoint(x: rect.minX, y: rect.minY))
        }
        path.closeSubpath()
        return path
    }
}

#Preview {
    @Previewable @State var mode = HistogramView.Mode.rgb
    let bell = { (center: Double) in
        (0..<256).map { i in exp(-pow((Double(i) - center) / 40, 2)) }
    }
    HistogramView(
        bins: .init(red: bell(150), green: bell(120), blue: bell(90), luminance: bell(125)),
        mode: $mode, shadowsClipped: false, highlightsClipped: true, isShowingClipping: false,
        labels: .init(
            histogram: "Histogram", switchMode: "Click to switch", shadowsClipped: "Shadows",
            highlightsClipped: "Highlights", toggleClipping: "Show clipping (J)"),
        onToggleClipping: {}
    )
    .frame(width: 292)
    .padding()
    .background(Color.panelBackground)
}

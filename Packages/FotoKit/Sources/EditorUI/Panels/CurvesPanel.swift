import DesignSystem
import EditModel
import SwiftUI

/// Curves tool: pick a curve (RGB, R, G, B or one of the color curves), then edit its points
/// (PRODUCT_SPEC.md §5).
struct CurvesPanel: View {
    @Bindable var session: EditorSession

    private var title: String { EditorTool.curves.title }
    private var channel: CurveChannel { session.curveChannel }

    private let toneColumns = Array(repeating: GridItem(.flexible(), spacing: DS.Spacing.s), count: 4)
    private let colorColumns = Array(repeating: GridItem(.flexible(), spacing: DS.Spacing.s), count: 2)

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.m) {
            SectionHeader(
                title,
                isModified: !session.adjustments.isNeutral(.curves),
                resetLabel: String(localized: "Reset \(title)", bundle: .module)
            ) {
                session.reset(.curves, actionName: String(localized: "Reset \(title)", bundle: .module))
            }

            LazyVGrid(columns: toneColumns, spacing: DS.Spacing.s) {
                ForEach(CurveChannel.toneChannels, id: \.self) { chip(for: $0) }
            }
            LazyVGrid(columns: colorColumns, spacing: DS.Spacing.s) {
                ForEach(CurveChannel.colorChannels, id: \.self) { chip(for: $0) }
            }

            Text(Self.title(of: channel))
                .font(.controlLabel.weight(.semibold))
                .padding(.top, DS.Spacing.xs)

            editor
                .id(channel)  // fresh drag state per curve

            HStack(alignment: .firstTextBaseline) {
                Text(
                    String(
                        localized: "Click to add a point, drag to move it, double-click to remove it.", bundle: .module)
                )
                .font(.captionText)
                .foregroundStyle(Color.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: DS.Spacing.s)
                Button(String(localized: "Reset Curve", bundle: .module)) {
                    session.resetCurve(channel)
                }
                .controlSize(.small)
                .disabled(!session.isCurveModified(channel))
            }
        }
    }

    // MARK: Channel picker

    private func chip(for channel: CurveChannel) -> some View {
        SelectableChip(Self.shortTitle(of: channel), isSelected: self.channel == channel) {
            session.curveChannel = channel
        }
        .overlay(alignment: .topTrailing) {
            if session.isCurveModified(channel) {
                Circle()
                    .fill(Color.modifiedIndicator)
                    .frame(width: DS.Size.modifiedDot, height: DS.Size.modifiedDot)
                    .padding(DS.Spacing.xs)
            }
        }
        .help(Self.title(of: channel))
        .accessibilityLabel(Self.title(of: channel))
    }

    // MARK: Editor

    /// The photo's histogram behind the tone curves: luminance for RGB, the channel for R, G, B.
    private func histogram(for channel: CurveChannel) -> [Double] {
        guard let bins = session.histogramState.histogram?.bins() else { return [] }
        switch channel {
        case .rgb: return bins.luminance
        case .red: return bins.red
        case .green: return bins.green
        case .blue: return bins.blue
        case .hueVsHue, .hueVsSaturation, .hueVsLuminance, .luminanceVsSaturation: return []
        }
    }

    private var editor: some View {
        let points = session.curvePoints(channel)
        let channel = channel
        return CurveEditor(
            samples: CurveSpline(points, channel: channel).samples(count: 256),
            points: points.map { CGPoint(x: $0.x, y: $0.y) },
            tint: Self.tint(of: channel),
            spectrum: Self.spectrum(of: channel),
            histogram: histogram(for: channel),
            reference: channel.isTone ? .diagonal : .horizontal(CurveChannel.neutralLevel),
            accessibilityLabel: Self.title(of: channel),
            onAdd: { location in session.addCurvePoint(at: location.x, channel: channel) },
            onMove: { index, location in
                session.moveCurvePoint(index, to: CurvePoint(x: location.x, y: location.y), channel: channel)
            },
            onEnd: { session.endCurveEdit() },
            onRemove: { index in session.removeCurvePoint(index, channel: channel) }
        )
    }

    // MARK: Presentation

    static func title(of channel: CurveChannel) -> String {
        switch channel {
        case .rgb: String(localized: "RGB", bundle: .module)
        case .red: String(localized: "Red", bundle: .module)
        case .green: String(localized: "Green", bundle: .module)
        case .blue: String(localized: "Blue", bundle: .module)
        case .hueVsHue: String(localized: "Hue vs Hue", bundle: .module)
        case .hueVsSaturation: String(localized: "Hue vs Saturation", bundle: .module)
        case .hueVsLuminance: String(localized: "Hue vs Luminance", bundle: .module)
        case .luminanceVsSaturation: String(localized: "Luminance vs Saturation", bundle: .module)
        }
    }

    static func shortTitle(of channel: CurveChannel) -> String {
        switch channel {
        case .rgb: String(localized: "RGB", bundle: .module)
        case .red: String(localized: "R", bundle: .module, comment: "Red curve")
        case .green: String(localized: "G", bundle: .module, comment: "Green curve")
        case .blue: String(localized: "B", bundle: .module, comment: "Blue curve")
        case .hueVsHue: String(localized: "Hue vs Hue", bundle: .module)
        case .hueVsSaturation: String(localized: "Hue vs Sat", bundle: .module)
        case .hueVsLuminance: String(localized: "Hue vs Lum", bundle: .module)
        case .luminanceVsSaturation: String(localized: "Lum vs Sat", bundle: .module)
        }
    }

    static func tint(of channel: CurveChannel) -> Color {
        switch channel {
        case .red: .curveRed
        case .green: .curveGreen
        case .blue: .curveBlue
        default: .curveTone
        }
    }

    /// Colors along x behind the curve: the OKLCh hue circle (the x axis of hue curves) or
    /// a dark-to-light ramp (Luminance vs Saturation). Tone curves get none.
    static func spectrum(of channel: CurveChannel) -> [Color] {
        if channel == .luminanceVsSaturation {
            return [.black, .white]
        }
        guard channel.isPeriodic else { return [] }
        let stops = 24
        return (0...stops).map { step in
            let hue = Double(step) / Double(stops) * 2 * .pi
            let c = Color.curveSpectrumChroma
            let rgb = OKLab.toLinearSRGB(Color.curveSpectrumLightness, c * cos(hue), c * sin(hue))
            return Color(
                .sRGBLinear, red: min(max(rgb.r, 0), 1), green: min(max(rgb.g, 0), 1), blue: min(max(rgb.b, 0), 1))
        }
    }
}

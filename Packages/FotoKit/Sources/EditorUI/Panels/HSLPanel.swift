import DesignSystem
import EditModel
import SwiftUI

/// HSL tool: pick one of eight color ranges, or pick a color from the photo with the pipette,
/// then adjust its hue, saturation, luminance and variance (PRODUCT_SPEC.md §5, DESIGN_GUIDELINES.md §4.3).
struct HSLPanel: View {
    @Bindable var session: EditorSession

    private var title: String { EditorTool.hsl.title }

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.m) {
            HSLBandPicker(items: bandItems, selection: selection)
            pickedColorsRow

            switch selection.wrappedValue {
            case .band(let band):
                bandEditor(band)
            case .colorRange(let id):
                if let range = session.hslColorRange(id) {
                    colorRangeEditor(range)
                }
            }
        }
    }

    /// The session's selection, falling back to the first band if the selected range is gone
    /// (e.g. after undoing its creation).
    private var selection: Binding<HSLSelection> {
        Binding(
            get: {
                if case .colorRange(let id) = session.hslSelection, session.hslColorRange(id) == nil {
                    return .band(.red)
                }
                return session.hslSelection
            },
            set: { session.hslSelection = $0 }
        )
    }

    // MARK: Bands

    @ViewBuilder
    private func bandEditor(_ band: HSLBand) -> some View {
        Text(band.title)
            .font(.controlLabel.weight(.semibold))
            .padding(.top, DS.Spacing.xs)

        let index = Self.index(of: band)
        ParameterSlider(
            parameter: .hsl(band, .hue), trackStyle: .gradient(Color.hslHueTrack(index)), session: session)
        ParameterSlider(
            parameter: .hsl(band, .saturation), trackStyle: .gradient(Color.hslSaturationTrack(index)),
            session: session)
        ParameterSlider(
            parameter: .hsl(band, .luminance), trackStyle: .gradient(Color.hslLuminanceTrack(index)),
            session: session)
        ParameterSlider(parameter: .hsl(band, .variance), session: session)
            .help(Self.varianceHelp)
    }

    /// Tooltip of the variance sliders.
    private static var varianceHelp: String {
        String(
            localized: "Color contrast within this color: more makes its shades differ more, less makes it more even",
            bundle: .module)
    }

    private var bandItems: [HSLBandItem<HSLSelection>] {
        HSLBand.allCases.map { band in
            HSLBandItem(
                id: .band(band), title: band.title, color: Color.hslBand(Self.index(of: band)),
                isModified: !session.adjustments.hsl[band].isNeutral)
        }
    }

    /// Position of the band in `HSLBand.allCases`, which is the index used by the design tokens.
    private static func index(of band: HSLBand) -> Int {
        HSLBand.allCases.firstIndex(of: band) ?? 0
    }

    // MARK: Picked colors

    private var pickedColorsRow: some View {
        HStack(spacing: DS.Spacing.s) {
            Toggle(isOn: $session.isPickingHSLColor) {
                Image(systemName: "eyedropper")
                    .frame(width: DS.Size.hslSwatch, height: DS.Size.hslSwatch)
            }
            .toggleStyle(.button)
            .buttonBorderShape(.circle)
            .disabled(session.source == nil || !session.canAddHSLColorRange)
            .help(pipetteHelp)
            .accessibilityLabel(String(localized: "Pick Color from Photo", bundle: .module))

            if !session.adjustments.hsl.colorRanges.isEmpty {
                HSLBandPicker(items: colorRangeItems, selection: selection, fillsWidth: false)
            } else {
                Text(String(localized: "Pick a color from the photo", bundle: .module))
                    .font(.captionText)
                    .foregroundStyle(Color.textSecondary)
            }
            Spacer(minLength: 0)
        }
    }

    private var pipetteHelp: String {
        session.canAddHSLColorRange
            ? String(localized: "Pick a color from the photo to adjust the colors around it", bundle: .module)
            : String(localized: "Up to \(HSLAdjustments.maximumColorRanges) picked colors", bundle: .module)
    }

    private var colorRangeItems: [HSLBandItem<HSLSelection>] {
        session.adjustments.hsl.colorRanges.enumerated().map { index, range in
            HSLBandItem(
                id: .colorRange(range.id), title: Self.title(ofRangeAt: index), color: Self.swatch(for: range),
                isModified: !range.adjustments.isNeutral)
        }
    }

    private static func title(ofRangeAt index: Int) -> String {
        String(localized: "Picked Color \(index + 1)", bundle: .module)
    }

    @ViewBuilder
    private func colorRangeEditor(_ range: HSLColorRange) -> some View {
        let index = session.adjustments.hsl.colorRanges.firstIndex(of: range) ?? 0
        let hue = Self.displayHue(of: range)
        HStack {
            Text(Self.title(ofRangeAt: index))
                .font(.controlLabel.weight(.semibold))
            Spacer()
            Button {
                session.removeHSLColorRange(
                    range.id, actionName: String(localized: "Remove Picked Color", bundle: .module))
            } label: {
                Image(systemName: "trash")
            }
            .buttonStyle(.borderless)
            .help(String(localized: "Remove Picked Color", bundle: .module))
            .accessibilityLabel(String(localized: "Remove Picked Color", bundle: .module))
        }
        .padding(.top, DS.Spacing.xs)

        rangeSlider(range, component: .hue, track: Color.hslHueTrack(hue: hue))
        rangeSlider(range, component: .saturation, track: Color.hslSaturationTrack(hue: hue))
        rangeSlider(range, component: .luminance, track: Color.hslLuminanceTrack(hue: hue))
        rangeSlider(range, component: .variance, track: nil)
            .help(Self.varianceHelp)
        sizeSlider(range)
    }

    /// Hue, saturation or luminance of a picked range, on the same scale as the band sliders.
    private func rangeSlider(_ range: HSLColorRange, component: ColorComponent, track: [Color]?) -> some View {
        let descriptor = ParameterDescriptor.descriptor(for: .hsl(.red, component))
        let keyPath: WritableKeyPath<HSLBandValues, Double> =
            switch component {
            case .hue: \.hue
            case .saturation: \.saturation
            case .luminance: \.luminance
            case .variance: \.variance
            }
        return AdjustmentSlider(
            descriptor.title,
            value: Binding(
                get: { session.hslColorRange(range.id)?.adjustments[keyPath: keyPath] ?? descriptor.neutral },
                set: { value in
                    session.updateHSLColorRange(range.id) {
                        $0.adjustments[keyPath: keyPath] = descriptor.clamped(value)
                    }
                }
            ),
            in: descriptor.range,
            neutral: descriptor.neutral,
            step: descriptor.step,
            trackStyle: track.map { .gradient($0) } ?? .standard,
            format: descriptor.formatted,
            onEditingChanged: interactionHandler(descriptor.title)
        )
    }

    /// Size of the region around the picked color.
    private func sizeSlider(_ range: HSLColorRange) -> some View {
        let title = String(localized: "Range", bundle: .module)
        let bounds = HSLColorRange.rangeBounds
        return AdjustmentSlider(
            title,
            value: Binding(
                get: { session.hslColorRange(range.id)?.range ?? HSLColorRange.defaultRange },
                set: { value in
                    session.updateHSLColorRange(range.id) {
                        $0.range = min(max(value, bounds.lowerBound), bounds.upperBound)
                    }
                }
            ),
            in: bounds,
            neutral: HSLColorRange.defaultRange,
            format: { ParameterDescriptor.format($0, as: .unsignedInteger) },
            onEditingChanged: interactionHandler(title)
        )
    }

    private func interactionHandler(_ title: String) -> (Bool) -> Void {
        { isEditing in
            if isEditing {
                session.beginInteraction()
            } else {
                session.endInteraction(actionName: String(localized: "Change \(title)", bundle: .module))
            }
        }
    }

    // MARK: Color helpers

    /// The picked color itself, as shown on its swatch.
    private static func swatch(for range: HSLColorRange) -> Color {
        let rgb = OKLab.toLinearSRGB(range.lightness, range.a, range.b)
        func unit(_ v: Double) -> Double { min(max(v, 0), 1) }
        return Color(.sRGBLinear, red: unit(rgb.r), green: unit(rgb.g), blue: unit(rgb.b))
    }

    /// HSV hue in degrees of the picked color, for the slider tracks.
    private static func displayHue(of range: HSLColorRange) -> Double {
        let rgb = OKLab.toLinearSRGB(range.lightness, range.a, range.b)
        let (r, g, b) = (max(rgb.r, 0), max(rgb.g, 0), max(rgb.b, 0))
        let maximum = max(r, g, b)
        let delta = maximum - min(r, g, b)
        guard delta > 0 else { return 0 }
        let sector: Double =
            if maximum == r {
                (g - b) / delta
            } else if maximum == g {
                (b - r) / delta + 2
            } else {
                (r - g) / delta + 4
            }
        return (sector * 60 + 360).truncatingRemainder(dividingBy: 360)
    }
}

import DesignSystem
import EditModel
import SwiftUI

/// Color panel: white balance (preset menu, pipette, temperature in Kelvin for RAW, tint),
/// then vibrance and saturation (PRODUCT_SPEC.md §5 "Farbe").
struct ColorPanel: View {
    @Bindable var session: EditorSession

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.m) {
            SectionHeader(
                EditorTool.color.title,
                isModified: !session.adjustments.isNeutral(.color),
                resetLabel: String(localized: "Reset \(EditorTool.color.title)", bundle: .module)
            ) {
                session.reset(
                    .color, actionName: String(localized: "Reset \(EditorTool.color.title)", bundle: .module))
            }
            if let maskID = session.targetMaskID {
                MaskWhiteBalanceRow(session: session, maskID: maskID)
            } else {
                whiteBalanceRow
            }
            ParameterSlider(
                parameter: .temperature, trackStyle: .gradient(Color.temperatureTrack),
                // A mask's temperature is relative to the balanced photo: no Kelvin.
                format: session.asShotTemperature == nil || session.targetMaskID != nil
                    ? nil : { value in session.temperatureText(value) ?? "" },
                session: session)
            ParameterSlider(parameter: .tint, trackStyle: .gradient(Color.tintTrack), session: session)
            ParameterSlider(parameter: .vibrance, session: session)
            ParameterSlider(parameter: .saturation, session: session)
        }
    }

    // MARK: White balance

    private var whiteBalanceRow: some View {
        HStack(spacing: DS.Spacing.s) {
            Text(String(localized: "White Balance", bundle: .module))
                .font(.controlLabel)
            Spacer(minLength: DS.Spacing.s)
            Picker(String(localized: "White Balance", bundle: .module), selection: presetSelection) {
                ForEach(session.whiteBalancePresets, id: \.self) { preset in
                    Text(Self.title(for: preset)).tag(Optional(preset))
                }
                if session.currentWhiteBalancePreset == nil {
                    Divider()
                    Text(String(localized: "Custom", bundle: .module)).tag(WhiteBalancePreset?.none)
                }
            }
            .pickerStyle(.menu)
            .labelsHidden()
            .fixedSize()
            .disabled(session.source == nil)
            .help(String(localized: "White balance preset", bundle: .module))

            WhiteBalancePipetteToggle(session: session)
        }
    }

    /// Choosing a preset applies it; "Custom" only shows that the values match no preset.
    private var presetSelection: Binding<WhiteBalancePreset?> {
        Binding(
            get: { session.currentWhiteBalancePreset },
            set: { preset in
                guard let preset else { return }
                let actionName = String(localized: "White Balance \(Self.title(for: preset))", bundle: .module)
                Task { await session.applyWhiteBalancePreset(preset, actionName: actionName) }
            })
    }

    static func title(for preset: WhiteBalancePreset) -> String {
        switch preset {
        case .asShot: String(localized: "As Shot", bundle: .module)
        case .auto: String(localized: "Auto", bundle: .module)
        case .daylight: String(localized: "Daylight", bundle: .module)
        case .cloudy: String(localized: "Cloudy", bundle: .module)
        case .shade: String(localized: "Shade", bundle: .module)
        case .tungsten: String(localized: "Tungsten", bundle: .module)
        case .fluorescent: String(localized: "Fluorescent", bundle: .module)
        case .flash: String(localized: "Flash", bundle: .module)
        }
    }
}

/// Round pipette toggle of the white balance row: the next click on the photo makes that spot
/// neutral. Shared by the Color panel and a mask's Color section (`pickWhiteBalance` routes it).
struct WhiteBalancePipetteToggle: View {
    @Bindable var session: EditorSession

    var body: some View {
        Toggle(isOn: $session.isPickingWhiteBalance) {
            Image(systemName: "eyedropper")
                .frame(width: DS.Size.pipetteButton, height: DS.Size.pipetteButton)
        }
        .toggleStyle(.button)
        .buttonBorderShape(.circle)
        .disabled(session.source == nil)
        .help(
            String(localized: "Click something in the photo that should be neutral grey or white", bundle: .module)
        )
        .accessibilityLabel(String(localized: "Pick White Balance from Photo", bundle: .module))
    }
}

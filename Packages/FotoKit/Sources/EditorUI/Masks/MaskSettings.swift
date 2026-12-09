import DesignSystem
import EditModel
import SwiftUI

/// Tools of the selected mask's shape: brush settings or the radial gradient's softness.
struct MaskShapeSettings: View {
    @Bindable var session: EditorSession
    let mask: LocalAdjustmentMask
    let shape: MaskShape

    private var editing: MaskEditingState { session.maskEditing }

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.m) {
            switch shape {
            case .linearGradient:
                hint(
                    String(
                        localized:
                            "Drag the end points on the photo to rotate the gradient and make it softer or harder. Drag the middle to move it.",
                        bundle: .module))
            case .radialGradient:
                hint(
                    String(
                        localized: "Drag the handles on the photo to move, resize and rotate the oval.", bundle: .module
                    ))
                featherSlider
            case .brush:
                brushSettings
            case .lasso:
                lassoSettings
            case .subject, .person, .background:
                SubjectSettings(session: session, mask: mask, shape: shape)
            case .object:
                ObjectSettings(session: session, mask: mask)
            }
        }
    }

    private func hint(_ text: String) -> some View {
        Text(text)
            .font(.captionText)
            .foregroundStyle(Color.textSecondary)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var featherSlider: some View {
        let feather: Double = {
            if case .radialGradient(let gradient) = mask.components.first?.kind { return gradient.feather }
            return RadialGradientMask().feather
        }()
        return AdjustmentSlider(
            String(localized: "Feather", bundle: .module),
            value: Binding(
                get: { feather },
                set: { value in
                    session.updateShape(of: mask.id) { kind in
                        guard case .radialGradient(var gradient) = kind else { return }
                        gradient.feather = value
                        kind = .radialGradient(gradient)
                    }
                }),
            in: RadialGradientMask.featherRange, neutral: RadialGradientMask().feather,
            format: Self.integer
        ) { isEditing in
            interaction(isEditing, String(localized: "Change Feather", bundle: .module))
        }
    }

    @ViewBuilder private var brushSettings: some View {
        Picker(String(localized: "Brush Mode", bundle: .module), selection: session.maskEditing.binding(\.isErasing)) {
            Text(String(localized: "Paint", bundle: .module)).tag(false)
            Text(String(localized: "Erase", bundle: .module)).tag(true)
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        hint(String(localized: "Paint over the photo with the mouse. [ and ] change the brush size.", bundle: .module))
        settingSlider(
            String(localized: "Size", bundle: .module), value: session.maskEditing.binding(\.brushRadius),
            range: BrushMask.Stroke.radiusRange, neutral: MaskEditingState().brushRadius, step: 0.1,
            format: { $0.formatted(.number.precision(.fractionLength(1))) + " %" })
        settingSlider(
            String(localized: "Feather", bundle: .module), value: session.maskEditing.binding(\.brushFeather),
            range: BrushMask.Stroke.featherRange, neutral: MaskEditingState().brushFeather, format: Self.integer)
        settingSlider(
            String(localized: "Flow", bundle: .module), value: session.maskEditing.binding(\.brushFlow),
            range: BrushMask.Stroke.flowRange, neutral: MaskEditingState().brushFlow, format: Self.integer)
    }

    @ViewBuilder private var lassoSettings: some View {
        Picker(
            String(localized: "Lasso Mode", bundle: .module),
            selection: session.maskEditing.binding(\.isLassoSubtracting)
        ) {
            Text(String(localized: "Add", bundle: .module)).tag(false)
            Text(String(localized: "Subtract", bundle: .module)).tag(true)
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        hint(
            String(
                localized:
                    "Draw around an area on the photo; releasing the mouse closes the outline. Hold ⌥ to switch between adding and subtracting.",
                bundle: .module))
        lassoFeatherSlider
    }

    private var lassoFeatherSlider: some View {
        let feather: Double = {
            if case .lasso(let lasso) = mask.components.first?.kind { return lasso.feather }
            return LassoMask.defaultFeather
        }()
        return AdjustmentSlider(
            String(localized: "Feather", bundle: .module),
            value: Binding(
                get: { feather },
                set: { value in
                    session.updateShape(of: mask.id) { kind in
                        guard case .lasso(var lasso) = kind else { return }
                        let range = LassoMask.featherRange
                        lasso.feather = min(max(value, range.lowerBound), range.upperBound)
                        kind = .lasso(lasso)
                    }
                }),
            in: LassoMask.featherRange, neutral: LassoMask.defaultFeather,
            format: Self.integer
        ) { isEditing in
            interaction(isEditing, String(localized: "Change Feather", bundle: .module))
        }
    }

    /// Brush settings are tool state, not part of the edit: no undo.
    private func settingSlider(
        _ title: String, value: Binding<Double>, range: ClosedRange<Double>, neutral: Double, step: Double = 1,
        format: @escaping (Double) -> String
    ) -> some View {
        AdjustmentSlider(title, value: value, in: range, neutral: neutral, step: step, format: format)
    }

    private func interaction(_ isEditing: Bool, _ actionName: String) {
        if isEditing {
            session.beginInteraction()
        } else {
            session.endInteraction(actionName: actionName)
        }
    }

    static func integer(_ value: Double) -> String {
        value.rounded().formatted(.number.precision(.fractionLength(0)))
    }
}

/// Invert, opacity, overlay and delete for the selected mask.
struct MaskOptions: View {
    @Bindable var session: EditorSession
    let mask: LocalAdjustmentMask

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.m) {
            AdjustmentSlider(
                String(localized: "Opacity", bundle: .module),
                value: Binding(
                    get: { mask.opacity },
                    set: { value in
                        session.hideMaskOverlay()
                        session.updateMask(mask.id) { $0.opacity = value }
                    }),
                in: LocalAdjustmentMask.opacityRange, neutral: LocalAdjustmentMask.opacityRange.upperBound,
                format: MaskShapeSettings.integer
            ) { isEditing in
                if isEditing {
                    session.beginInteraction()
                } else {
                    session.endInteraction(actionName: String(localized: "Change Opacity", bundle: .module))
                }
            }
            Toggle(
                String(localized: "Invert", bundle: .module),
                isOn: Binding(
                    get: { mask.isInverted },
                    set: { value in
                        session.changeMask(mask.id, actionName: String(localized: "Invert Mask", bundle: .module)) {
                            $0.isInverted = value
                        }
                    }))
            Toggle(
                String(localized: "Show Overlay (O)", bundle: .module),
                isOn: session.maskEditing.binding(\.isOverlayVisible))
            Button(role: .destructive) {
                session.deleteMask(mask.id, actionName: String(localized: "Delete Mask", bundle: .module))
            } label: {
                Label(String(localized: "Delete Mask", bundle: .module), systemImage: "trash")
            }
            .controlSize(.small)
        }
        .font(.controlLabel)
        .toggleStyle(.switch)
        .controlSize(.small)
    }
}

/// The adjustments applied inside the selected mask.
struct LocalAdjustmentSliders: View {
    @Bindable var session: EditorSession
    let mask: LocalAdjustmentMask

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.m) {
            SectionHeader(
                String(localized: "Adjustments", bundle: .module),
                isModified: !mask.adjustments.isNeutral,
                resetLabel: String(localized: "Reset Mask Adjustments", bundle: .module)
            ) {
                session.hideMaskOverlay()
                session.changeMask(mask.id, actionName: String(localized: "Reset Mask Adjustments", bundle: .module)) {
                    $0.adjustments = LocalAdjustments()
                }
            }
            Text(
                String(
                    localized:
                        "The other tools also edit this mask while it is selected, e.g. HSL, Curves or Detail.",
                    bundle: .module)
            )
            .font(.captionText)
            .foregroundStyle(Color.textSecondary)
            .fixedSize(horizontal: false, vertical: true)
            groupLabel(EditorTool.light.title)
            ForEach(Self.lightParameters, id: \.self) { parameter in
                slider(for: ParameterDescriptor.descriptor(for: parameter))
            }
            // The same color controls as the Color panel, for the masked area.
            groupLabel(EditorTool.color.title)
            MaskWhiteBalanceRow(session: session, maskID: mask.id)
            ForEach(Self.colorParameters, id: \.self) { parameter in
                slider(for: ParameterDescriptor.descriptor(for: parameter))
            }
            groupLabel(String(localized: "Tint Color", bundle: .module))
            ForEach(LocalAdjustments.tintParameters, id: \.self) { parameter in
                slider(for: ParameterDescriptor.descriptor(for: parameter))
            }
        }
    }

    /// The Color panel's parameters, in its order.
    private static let colorParameters: [ParameterID] = [.temperature, .tint, .vibrance, .saturation]

    private static let lightParameters = LocalAdjustments.parameters.filter {
        !LocalAdjustments.tintParameters.contains($0) && !colorParameters.contains($0)
    }

    private func groupLabel(_ title: String) -> some View {
        Text(title)
            .font(.captionText)
            .foregroundStyle(Color.textSecondary)
            .padding(.top, DS.Spacing.xs)
    }

    /// The tint's strength reads better as "Amount" than as the wheel's "Saturation".
    private func title(for descriptor: ParameterDescriptor) -> String {
        descriptor.id == .gradingGlobalSaturation ? String(localized: "Amount", bundle: .module) : descriptor.title
    }

    private func slider(for descriptor: ParameterDescriptor) -> some View {
        AdjustmentSlider(
            title(for: descriptor),
            value: Binding(
                get: { session.maskValue(descriptor.id, of: mask.id) },
                set: { session.setMaskValue($0, for: descriptor.id, of: mask.id) }),
            in: descriptor.range, neutral: descriptor.neutral, step: descriptor.step,
            trackStyle: trackStyle(for: descriptor.id), format: descriptor.formatted
        ) { isEditing in
            if isEditing {
                session.beginInteraction()
            } else {
                session.endInteraction(
                    actionName: String(localized: "Change \(title(for: descriptor))", bundle: .module))
            }
        }
    }

    private func trackStyle(for parameter: ParameterID) -> AdjustmentSlider.TrackStyle {
        switch parameter {
        case .temperature: .gradient(Color.temperatureTrack)
        case .tint: .gradient(Color.tintTrack)
        case .gradingGlobalHue: .gradient(Color.hueSpectrumTrack)
        case .gradingGlobalSaturation:
            .gradient(Color.hslSaturationTrack(hue: mask.adjustments.colorGrading.global.hue))
        default: .standard
        }
    }
}

/// White balance row of a mask: auto and pipette, used by the mask panel and by the Color panel
/// while a mask is edited. Like the Color panel's row, but light-source presets and Kelvin don't
/// apply: a mask's temperature shifts the already balanced photo, so "As Shot" or "Daylight" have
/// no meaning.
struct MaskWhiteBalanceRow: View {
    @Bindable var session: EditorSession
    let maskID: UUID

    var body: some View {
        HStack(spacing: DS.Spacing.s) {
            Text(String(localized: "White Balance", bundle: .module))
                .font(.controlLabel)
            Spacer(minLength: DS.Spacing.s)
            Button(String(localized: "Auto", bundle: .module)) {
                let actionName = String(localized: "Mask White Balance Auto", bundle: .module)
                Task { await session.autoMaskWhiteBalance(maskID, actionName: actionName) }
            }
            .disabled(session.source == nil)
            .help(String(localized: "Make the masked area neutral automatically", bundle: .module))
            WhiteBalancePipetteToggle(session: session)
        }
    }
}

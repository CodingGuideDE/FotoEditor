import DesignSystem
import EditModel
import SwiftUI

/// Color Grading tool: one color wheel at a time (shadows, midtones, highlights, global) with
/// its luminance, then balance and blending (PRODUCT_SPEC.md §5, DESIGN_GUIDELINES.md §4.3).
struct ColorGradingPanel: View {
    @Bindable var session: EditorSession
    @State private var selectedWheel: ColorWheelID = .midtones

    private var title: String { EditorTool.colorGrading.title }

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.m) {
            SectionHeader(
                title,
                isModified: !session.adjustments.isNeutral(.colorGrading),
                resetLabel: String(localized: "Reset \(title)", bundle: .module)
            ) {
                session.reset(.colorGrading, actionName: String(localized: "Reset \(title)", bundle: .module))
            }

            wheelSelector

            wheel(selectedWheel)
                .frame(maxWidth: .infinity)
                .padding(.vertical, DS.Spacing.s)

            ParameterSlider(parameter: .grading(selectedWheel, .luminance), session: session)

            VStack(alignment: .leading, spacing: DS.Spacing.m) {
                ParameterSlider(parameter: .gradingBalance, session: session)
                ParameterSlider(parameter: .gradingBlending, session: session)
            }
            .padding(.top, DS.Spacing.m)
        }
    }

    /// One chip per wheel; a dot marks wheels with an effect, so edits on hidden wheels stay
    /// visible. Chips share the width, unlike a segmented control, whose minimum width on
    /// macOS 26 is wider than the inspector.
    private var wheelSelector: some View {
        HStack(spacing: DS.Spacing.s) {
            ForEach(ColorWheelID.allCases) { wheel in
                let isModified = !session.adjustments.colorGrading[wheel].isNeutral
                SelectableChip(wheel.title, isSelected: selectedWheel == wheel, isModified: isModified) {
                    selectedWheel = wheel
                }
                .accessibilityValue(isModified ? String(localized: "Modified", bundle: .module) : "")
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(String(localized: "Color wheel", bundle: .module))
    }

    private func wheel(_ wheel: ColorWheelID) -> some View {
        let hue = ParameterID.grading(wheel, .hue)
        let saturation = ParameterID.grading(wheel, .saturation)
        return VStack(spacing: DS.Spacing.s) {
            ColorWheel(
                wheel.title,
                hue: Binding(get: { session.value(of: hue) }, set: { session.setValue($0, for: hue) }),
                saturation: Binding(
                    get: { session.value(of: saturation) }, set: { session.setValue($0, for: saturation) }),
                valueDescription: Self.describe
            ) { isEditing in
                if isEditing {
                    session.beginInteraction()
                } else {
                    session.endInteraction(
                        actionName: String(localized: "Change \(wheel.title) Color", bundle: .module))
                }
            }
            .id(wheel)
            Text(Self.describe(hue: session.value(of: hue), saturation: session.value(of: saturation)))
                .font(.captionText.monospacedDigit())
                .foregroundStyle(Color.textSecondary)
        }
    }

    private static func describe(hue: Double, saturation: Double) -> String {
        let hueText = ParameterDescriptor.descriptor(for: .gradingGlobalHue).formatted(hue)
        let saturationText = ParameterDescriptor.descriptor(for: .gradingGlobalSaturation).formatted(saturation)
        return String(localized: "Hue \(hueText) · Saturation \(saturationText)", bundle: .module)
    }
}

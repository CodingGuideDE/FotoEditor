import DesignSystem
import EditModel
import SwiftUI

/// Detail tool (PRODUCT_SPEC.md §5 tool 8): sharpening and noise reduction in two sections.
// SPEC: Clarity, texture and dehaze follow later in M5.
struct DetailPanel: View {
    @Bindable var session: EditorSession

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.xl) {
            SliderSection(
                title: String(localized: "Sharpening", bundle: .module),
                parameters: [.sharpenAmount, .sharpenRadius, .sharpenMasking], session: session)
            SliderSection(
                title: String(localized: "Noise Reduction", bundle: .module),
                parameters: [.noiseReductionLuminance, .noiseReductionColor], session: session)
        }
    }
}

/// Effects tool (PRODUCT_SPEC.md §5 tool 9): vignette, grain and fade.
struct EffectsPanel: View {
    @Bindable var session: EditorSession

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.xl) {
            SliderSection(
                title: String(localized: "Vignette", bundle: .module),
                parameters: [.vignetteAmount, .vignetteMidpoint, .vignetteFeather, .vignetteRoundness],
                session: session)
            SliderSection(
                title: String(localized: "Grain", bundle: .module),
                parameters: [.grainAmount, .grainSize, .grainRoughness], session: session)
            SliderSection(title: String(localized: "Fade", bundle: .module), parameters: [.fade], session: session)
        }
    }
}

/// A section header with its own reset, followed by the sliders of `parameters`.
private struct SliderSection: View {
    let title: String
    let parameters: [ParameterID]
    @Bindable var session: EditorSession

    private var isModified: Bool {
        parameters.contains { session.value(of: $0) != ParameterDescriptor.descriptor(for: $0).neutral }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.m) {
            SectionHeader(
                title, isModified: isModified,
                resetLabel: String(localized: "Reset \(title)", bundle: .module)
            ) {
                session.resetParameters(parameters, actionName: String(localized: "Reset \(title)", bundle: .module))
            }
            ForEach(parameters, id: \.self) { parameter in
                ParameterSlider(parameter: parameter, session: session)
            }
        }
    }
}

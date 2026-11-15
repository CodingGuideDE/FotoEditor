import DesignSystem
import EditModel
import SwiftUI

/// Slider panel generated from `ParameterDescriptor`s for one adjustment group.
struct AdjustmentPanel: View {
    let group: AdjustmentGroup
    let title: String
    @Bindable var session: EditorSession

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.m) {
            SectionHeader(
                title,
                isModified: !session.recipe.isNeutral(group),
                resetLabel: String(localized: "Reset \(title)", bundle: .module)
            ) {
                session.reset(group, actionName: String(localized: "Reset \(title)", bundle: .module))
            }
            ForEach(ParameterDescriptor.parameters(in: group)) { descriptor in
                slider(for: descriptor)
            }
        }
    }

    private func slider(for descriptor: ParameterDescriptor) -> some View {
        let binding = Binding(
            get: { session.value(of: descriptor.id) },
            set: { session.setValue($0, for: descriptor.id) }
        )
        return AdjustmentSlider(
            descriptor.title,
            value: binding,
            in: descriptor.range,
            neutral: descriptor.neutral,
            step: descriptor.step,
            trackStyle: trackStyle(for: descriptor.id),
            format: descriptor.formatted
        ) { isEditing in
            if isEditing {
                session.beginInteraction()
            } else {
                session.endInteraction(actionName: String(localized: "Change \(descriptor.title)", bundle: .module))
            }
        }
    }

    private func trackStyle(for parameter: ParameterID) -> AdjustmentSlider.TrackStyle {
        switch parameter {
        case .temperature: .gradient(Color.temperatureTrack)
        case .tint: .gradient(Color.tintTrack)
        default: .standard
        }
    }
}

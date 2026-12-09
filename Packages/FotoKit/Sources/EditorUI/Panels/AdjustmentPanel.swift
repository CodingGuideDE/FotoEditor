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
                isModified: !session.adjustments.isNeutral(group),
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
        ParameterSlider(parameter: descriptor.id, trackStyle: trackStyle(for: descriptor.id), session: session)
    }

    private func trackStyle(for parameter: ParameterID) -> AdjustmentSlider.TrackStyle {
        switch parameter {
        case .temperature: .gradient(Color.temperatureTrack)
        case .tint: .gradient(Color.tintTrack)
        default: .standard
        }
    }
}

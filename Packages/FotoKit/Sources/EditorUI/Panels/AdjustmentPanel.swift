import DesignSystem
import EditModel
import SwiftUI

/// Slider panel generated from `ParameterDescriptor`s for one adjustment group.
struct AdjustmentPanel: View {
    let group: AdjustmentGroup
    @Bindable var session: EditorSession

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.m) {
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

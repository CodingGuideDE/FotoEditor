import DesignSystem
import EditModel
import SwiftUI

/// An `AdjustmentSlider` bound to one recipe parameter, configured from its descriptor.
/// A drag, key press or reset is one undo step.
struct ParameterSlider: View {
    let parameter: ParameterID
    var title: String?
    var trackStyle: AdjustmentSlider.TrackStyle = .standard
    /// Value text instead of the descriptor's format (e.g. Kelvin for the temperature of RAW files).
    var format: ((Double) -> String)?
    @Bindable var session: EditorSession

    var body: some View {
        let descriptor = ParameterDescriptor.descriptor(for: parameter)
        let title = title ?? descriptor.title
        AdjustmentSlider(
            title,
            value: Binding(
                get: { session.value(of: parameter) },
                set: { session.setValue($0, for: parameter) }
            ),
            in: descriptor.range,
            neutral: descriptor.neutral,
            step: descriptor.step,
            trackStyle: trackStyle,
            format: format ?? descriptor.formatted
        ) { isEditing in
            if isEditing {
                session.beginInteraction()
            } else {
                session.endInteraction(actionName: String(localized: "Change \(title)", bundle: .module))
            }
        }
    }
}

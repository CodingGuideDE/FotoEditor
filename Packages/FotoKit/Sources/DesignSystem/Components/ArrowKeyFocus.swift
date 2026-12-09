import SwiftUI

extension FocusedValues {
    /// `true` while a control that steps its value with the arrow keys (AdjustmentSlider,
    /// ColorWheel) has keyboard focus. Screens use it to keep ← / → for that control.
    @Entry public var usesArrowKeys: Bool?
}

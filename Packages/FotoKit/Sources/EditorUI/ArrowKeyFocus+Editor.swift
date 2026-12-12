import DesignSystem
import SwiftUI

extension FocusedValues {
    /// `true` while a slider or color wheel has keyboard focus and uses ← / → itself
    /// (`FocusedValues.usesArrowKeys` from DesignSystem). Re-exported for the app's menu commands,
    /// which switch photos with the same keys only while this is not set (DESIGN_GUIDELINES.md §6).
    ///
    /// Commands read it directly with `@FocusedValue`. Copying it into observable state on every
    /// focus change made the window's toolbar and the commands update each other endlessly; AppKit
    /// then crashed with "more Update Constraints in Window passes than there are views" (clicking
    /// a preset, whose intensity slider appears and takes focus).
    public var arrowKeyControlFocused: Bool? { usesArrowKeys }
}

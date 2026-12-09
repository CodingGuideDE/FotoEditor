import SwiftUI

// Tokens of the "editing a mask" banner (DESIGN_GUIDELINES.md §5 Masken). Kept apart from
// Tokens.swift so parallel work doesn't edit the same file.

extension Color {
    /// Background of the banner above the tool panels while they edit a mask instead of the photo.
    public static let maskTargetBackground = Color.accentColor.opacity(0.18)
    /// Its outline, so the banner reads as a state, not as a list row.
    public static let maskTargetBorder = Color.accentColor.opacity(0.55)
}

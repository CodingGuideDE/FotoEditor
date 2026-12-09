import SwiftUI

// Tokens of the filmstrip below the editor canvas (DESIGN_GUIDELINES.md §2.1). Kept apart from
// Tokens.swift and LibraryTokens.swift so parallel work doesn't edit the same file.

extension DS {
    public enum Filmstrip {
        /// Height of the whole strip, padding included.
        public static let height: CGFloat = 68
        /// One thumbnail; 3:2 like most camera photos, cropped to fill.
        public static let thumbnail = CGSize(width: 66, height: 44)
        /// Photos other than the open one are dimmed so the current one stands out.
        public static let inactiveOpacity: Double = 0.55
        public static let hoverOpacity: Double = 0.85
    }
}

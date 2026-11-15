import SwiftUI

/// Design tokens (docs/DESIGN_GUIDELINES.md §3). Feature code uses only these values.
public enum DS {
    /// 4-pt grid.
    public enum Spacing {
        public static let xxs: CGFloat = 2
        public static let xs: CGFloat = 4
        public static let s: CGFloat = 8
        public static let m: CGFloat = 12
        public static let l: CGFloat = 16
        public static let xl: CGFloat = 24
    }

    public enum Radius {
        public static let small: CGFloat = 4
        public static let medium: CGFloat = 8
        public static let large: CGFloat = 12
    }

    public enum Size {
        public static let inspectorWidth: CGFloat = 300
        public static let toolTabHitArea: CGFloat = 28
        public static let sliderTrackHeight: CGFloat = 2
        public static let sliderKnob: CGFloat = 12
        public static let modifiedDot: CGFloat = 4
        public static let minimumWindow = CGSize(width: 1024, height: 700)
    }

    public enum Motion {
        public static let standard = Animation.easeOut(duration: 0.2)
    }
}

// MARK: - Colors

extension Color {
    /// Behind the photo. Near-black so the UI doesn't bias color perception.
    public static let canvasBackground = Color(white: 0.043)
    public static let panelBackground = Color(white: 0.086)
    public static let textPrimary = Color.primary
    public static let textSecondary = Color.secondary
    public static let sliderTrack = Color.white.opacity(0.15)
    public static let sliderFill = Color.white.opacity(0.85)
    public static let sliderKnob = Color.white
    public static let modifiedIndicator = Color.accentColor
    public static let maskOverlay = Color(red: 1, green: 0.231, blue: 0.188).opacity(0.45)
    public static let clipHighlights = Color(red: 1, green: 0.231, blue: 0.188)
    public static let clipShadows = Color(red: 0.039, green: 0.518, blue: 1)

    /// Track gradients for parameters whose direction has a color meaning.
    public static let temperatureTrack: [Color] = [Color(red: 0.25, green: 0.5, blue: 1), Color(red: 1, green: 0.85, blue: 0.3)]
    public static let tintTrack: [Color] = [Color(red: 0.3, green: 0.85, blue: 0.4), Color(red: 0.9, green: 0.35, blue: 0.85)]
}

extension CGColor {
    public static let canvasBackground = CGColor(gray: 0.043, alpha: 1)
}

// MARK: - Typography

extension Font {
    public static let sectionHeader = Font.system(size: 11, weight: .semibold)
    public static let controlLabel = Font.system(size: 13)
    public static let controlValue = Font.system(size: 13).monospacedDigit()
    public static let captionText = Font.system(size: 11)
    public static let emptyStateTitle = Font.system(size: 20, weight: .semibold)
}

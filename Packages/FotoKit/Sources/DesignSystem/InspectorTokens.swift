import SwiftUI

// Tokens of the inspector's tool tabs and section headers (DESIGN_GUIDELINES.md §4.2). Kept apart
// from Tokens.swift so parallel work doesn't edit the same file.

extension DS.Size {
    /// A tool tab with icon and name below it.
    public static let toolTabLabeledHeight: CGFloat = 44
    /// Tool tabs per row; more tools wrap into a second row.
    public static let toolTabsPerRow = 5
}

extension DS.Spacing {
    /// Left and right of the tool tabs. Less than `inspectorInset` because each tab's pill has
    /// room around its icon; the line below the tabs moves in to line up with the panel.
    public static let toolTabBarInset: CGFloat = 16
    /// Between two tabs in a row: enough that the selected pill stands apart from its neighbours.
    public static let toolTabColumnGap: CGFloat = 4
    /// Between the two rows of tabs.
    public static let toolTabRowGap: CGFloat = 8
    /// Between a tab's icon and its name.
    public static let toolTabIconLabelGap: CGFloat = 4
}

extension Font {
    public static let toolTabIcon = Font.system(size: 15)
    /// Name below a tool tab's icon.
    public static let toolTabLabel = Font.system(size: 10, weight: .medium)
    /// The visible "Reset …" button of a section header.
    public static let sectionResetLabel = Font.system(size: 11, weight: .medium)
}

extension Color {
    /// Background of the selected tool tab.
    public static let toolTabSelectedFill = Color.accentColor.opacity(0.18)
    public static let toolTabHoverFill = Color.white.opacity(0.06)
}

extension DS.Motion {
    /// Tool names shrink at most this far to fit a tab ("Color Grading").
    public static let toolTabLabelMinimumScale: CGFloat = 0.8
}

// MARK: Tool header, sliders and the before/after split (DESIGN_GUIDELINES.md §2.1, §4.1)

extension Font {
    /// Name of the selected tool above its panel ("Light").
    public static let toolHeaderTitle = Font.system(size: 20, weight: .semibold)
    /// The shortcut badge next to it ("3").
    public static let shortcutBadge = Font.system(size: 11, weight: .medium)
}

extension Color {
    public static let shortcutBadgeStroke = Color.white.opacity(0.18)
    /// The line between before and after on the canvas.
    public static let compareLine = Color.white
}

extension DS.Size {
    public static let shortcutBadgeStroke: CGFloat = 1
    /// Dot left of a slider's name while its value differs from neutral.
    public static let sliderModifiedDot: CGFloat = 4
    /// The line of the before/after split, its round grip and the area that can be dragged.
    public static let compareLineWidth: CGFloat = 2
    public static let compareHandle: CGFloat = 30
    public static let compareHitWidth: CGFloat = 24
}

extension DS.Motion {
    /// The slider knob grows a little while it is dragged.
    public static let sliderKnobDragScale: CGFloat = 1.25
    /// Where the before/after line starts and how far it can go to either side.
    public static let compareDefaultSplit: Double = 0.5
    public static let compareSplitRange: ClosedRange<Double> = 0.02...0.98
    /// Arrow keys and VoiceOver move the line by this fraction of the canvas.
    public static let compareSplitStep: Double = 0.05
}

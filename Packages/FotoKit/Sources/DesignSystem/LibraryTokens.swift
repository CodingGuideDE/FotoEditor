import SwiftUI

// Tokens of the library grid (DESIGN_GUIDELINES.md §2.2 and §3.4). Kept apart from Tokens.swift
// so library and editor work don't edit the same file.

extension DS.Size {
    /// Range and step of the thumbnail size slider and of ⌘+ / ⌘−.
    public static let libraryThumbnailRange: ClosedRange<CGFloat> = 110...280
    public static let libraryThumbnailStep: CGFloat = 34
    /// Thumbnails are decoded at one of these edge lengths (points), so moving the size slider
    /// doesn't decode every photo again for each step.
    public static let libraryThumbnailDecodeSizes: [CGFloat] = [180, 280]
    /// Gap between thumbnails in the library grid.
    public static let libraryGridSpacing: CGFloat = 8
    /// Hit area of the round select button on a thumbnail.
    public static let thumbnailSelectButton: CGFloat = 28
    /// Selection ring on a thumbnail; a bit stronger than the hover ring.
    public static let selectionStroke: CGFloat = 3
    /// Width of the thumbnail size slider in the toolbar, including its two photo icons; leaves
    /// the track about 100 pt so the knob has room to move.
    public static let libraryThumbnailSlider: CGFloat = 170
    /// Square the small and large photo icons beside the size slider are centered in, so both
    /// take the same room and the track sits in the middle of the toolbar capsule.
    public static let libraryThumbnailSliderIcon: CGFloat = 20
    /// Library sidebar column.
    public static let librarySidebarMin: CGFloat = 180
    public static let librarySidebarIdeal: CGFloat = 210
    public static let librarySidebarMax: CGFloat = 280
    /// Space kept free below the grid so the floating selection bar never covers a thumbnail.
    public static let selectionBarClearance: CGFloat = 72
}

extension DS.Motion {
    /// Hovered thumbnail grows slightly; a selected one shrinks inside its ring.
    public static let thumbnailHoverScale: CGFloat = 1.025
    public static let thumbnailSelectedScale: CGFloat = 0.93
    /// Thumbnails fade in from this blur once decoded.
    public static let thumbnailAppearBlur: CGFloat = 8
    public static let thumbnailAppear = Animation.easeOut(duration: 0.3)
    /// Tiles moving to new places (sorting, filtering, removing, resizing).
    public static let gridReflow = Animation.easeInOut(duration: 0.25)
    /// Removed tiles shrink to this scale while they fade out.
    public static let tileRemovalScale: CGFloat = 0.8
    /// The selection bar slides in from the bottom.
    public static let selectionBar = Animation.timingCurve(0.2, 0.8, 0.2, 1, duration: 0.28)
    /// A thumbnail grows into the editor canvas when a photo is opened.
    public static let openZoom = Animation.timingCurve(0.2, 0.8, 0.2, 1, duration: 0.34)
    /// The zoomed thumbnail fades out once the editor has drawn the photo behind it.
    public static let openZoomFadeOut = Animation.easeOut(duration: 0.2)
    /// The thumbnail stays on the canvas at most this long while the photo is still loading.
    public static let openZoomMaximumHold = Duration.seconds(4)
    /// Closing: the edited photo shrinks from the canvas back into its thumbnail.
    public static let closeZoom = Animation.timingCurve(0.2, 0.8, 0.2, 1, duration: 0.32)
    /// Closing waits at most this long for the picture of the edit; otherwise it only crossfades.
    public static let closeZoomSnapshotTimeout = Duration.milliseconds(250)
}

extension Font {
    /// Day headings in the library grid ("Today", "3 December 2026").
    public static let librarySectionTitle = Font.system(size: 15, weight: .semibold)
    /// The round select symbol on a hovered or selected thumbnail.
    public static let thumbnailSelectSymbol = Font.system(size: 18)
}

extension Color {
    /// Scrim behind the file name that appears on a hovered thumbnail.
    public static let thumbnailScrim = Color.black.opacity(0.65)
    /// Pinned day headings; the grid scrolls visibly underneath.
    public static let libraryHeaderBackground = Color.canvasBackground.opacity(0.8)
    /// Fill of the drop zone while files are dragged over the window.
    public static let dropTargetFill = Color.accentColor.opacity(0.1)
}

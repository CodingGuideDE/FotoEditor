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
        /// Space between the inspector's edges and its content, on both sides.
        public static let inspectorInset: CGFloat = 24
    }

    public enum Radius {
        public static let small: CGFloat = 4
        public static let medium: CGFloat = 8
        public static let large: CGFloat = 12
        public static let thumbnail: CGFloat = 4
    }

    public enum Size {
        /// Wide enough for the widest panel rows (e.g. the color wheel selector) with
        /// `Spacing.inspectorInset` on both sides.
        public static let inspectorWidth: CGFloat = 340
        /// Height of a preset thumbnail in the two-column presets grid: square when no scroll bar
        /// takes width. Fixed instead of following the column width: with classic scroll bars (a
        /// mouse connected), a width-dependent height made the scroll bar appear and disappear
        /// endlessly, and AppKit crashed with a layout loop.
        public static let presetThumbnailHeight: CGFloat = (inspectorWidth - 2 * Spacing.inspectorInset - Spacing.s) / 2
        /// Height of the curve editor: square at the inspector's full content width. Fixed for the
        /// same reason as `presetThumbnailHeight`.
        public static let curveEditorHeight: CGFloat = inspectorWidth - 2 * Spacing.inspectorInset
        public static let toolTabHitArea: CGFloat = 28
        public static let sliderTrackHeight: CGFloat = 2
        public static let sliderKnob: CGFloat = 12
        /// Invisible grab area of the slider track and knob; much taller than the 12 pt knob, so it
        /// is easy to hit, without changing the look or the layout height.
        public static let sliderHitHeight: CGFloat = 28
        public static let modifiedDot: CGFloat = 4
        public static let minimumWindow = CGSize(width: 1024, height: 700)
        /// Crop box: visible handle bar length and thickness, and the grab area around handles.
        public static let cropHandleLength: CGFloat = 18
        public static let cropHandleThickness: CGFloat = 3
        public static let cropHitArea: CGFloat = 28
        public static let cropBorderWidth: CGFloat = 1
        public static let cropGuideWidth: CGFloat = 0.5
        public static let chipHeight: CGFloat = 26
        /// Curve editor: point marker, its grab radius, curve and grid line widths.
        public static let curvePoint: CGFloat = 9
        public static let curveHitRadius: CGFloat = 12
        public static let curveLineWidth: CGFloat = 1.5
        public static let curveGridWidth: CGFloat = 0.5
        public static let curveReferenceDash: [CGFloat] = [3, 3]
        /// Edge length of a square thumbnail in the library grid.
        public static let libraryThumbnail: CGFloat = 168
        /// Border width for selection, hover and drop-target highlights.
        public static let highlightStroke: CGFloat = 2
        /// Dash pattern of the dashed drop-target border.
        public static let dropTargetDash: [CGFloat] = [8, 6]
        /// Diameter of a color wheel in the Color Grading panel.
        public static let colorWheel: CGFloat = 188
        /// Diameter of the draggable point on a color wheel.
        public static let colorWheelHandle: CGFloat = 14
        /// Diameter of a band swatch in the HSL band picker.
        public static let hslSwatch: CGFloat = 22
        /// Icon area of round pipette toggles (white balance).
        public static let pipetteButton: CGFloat = 22
        /// Visible size and hit area of the mask handles on the canvas.
        public static let maskHandle: CGFloat = 12
        public static let maskHandleHitArea: CGFloat = 24
        /// Distance of the radial gradient's rotation handle beyond the ellipse.
        public static let maskRotationHandleOffset: CGFloat = 28
        public static let maskGuideLine: CGFloat = 1.5
        public static let maskGuideDash: [CGFloat] = [5, 4]
        /// Width of the zoom percentage in the canvas zoom capsule, so the capsule doesn't jump.
        public static let zoomLabelWidth: CGFloat = 48
        /// Histogram plot at the bottom of the inspector (DESIGN_GUIDELINES.md §4).
        public static let histogramHeight: CGFloat = 60
        /// Side of the clipping triangles in the histogram's top corners.
        public static let clippingIndicator: CGFloat = 9
        /// Sheet that saves an own preset (name and groups).
        public static let savePresetSheetWidth: CGFloat = 320
    }

    public enum Motion {
        public static let standard = Animation.easeOut(duration: 0.2)

        /// Zoom between the whole photo (crop tool) and the cropped result (every other tool).
        public static let cropZoomDuration: TimeInterval = 0.35

        /// Ease-in-out (cubic) for animations driven frame by frame outside SwiftUI, e.g. the
        /// Metal canvas. `t` and the result are in 0…1.
        public static func easeInOut(_ t: Double) -> Double {
            let t = min(max(t, 0), 1)
            return t < 0.5 ? 4 * t * t * t : 1 - pow(-2 * t + 2, 3) / 2
        }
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
    /// Placeholder behind thumbnails that are still loading.
    public static let thumbnailPlaceholder = Color.white.opacity(0.06)
    /// Background of small badges on thumbnails (RAW …).
    public static let badgeBackground = Color.black.opacity(0.55)
    public static let badgeText = Color.white
    public static let maskOverlay = Color(red: 1, green: 0.231, blue: 0.188).opacity(0.45)
    /// Mask handles and guide lines on the canvas: white with a dark shadow, readable on any photo.
    public static let maskHandle = Color.white
    public static let maskGuide = Color.white.opacity(0.9)
    public static let maskGuideShadow = Color.black.opacity(0.6)
    /// Background of the selected row in inspector lists (mask list).
    public static let listSelection = Color.accentColor.opacity(0.25)
    public static let clipHighlights = Color(red: 1, green: 0.231, blue: 0.188)
    public static let clipShadows = Color(red: 0.039, green: 0.518, blue: 1)
    /// Histogram fills: the three channels are added up (plus-lighter), so where they overlap the
    /// fill turns white, like the photo's own gray tones.
    public static let histogramRed = Color(red: 0.85, green: 0.15, blue: 0.15)
    public static let histogramGreen = Color(red: 0.15, green: 0.75, blue: 0.2)
    public static let histogramBlue = Color(red: 0.2, green: 0.35, blue: 0.95)
    public static let histogramLuminance = Color.white.opacity(0.55)
    /// Clipping triangle while nothing is clipped.
    public static let clippingIndicatorIdle = Color.white.opacity(0.2)
    /// Histogram drawn behind a curve.
    public static let curveHistogram = Color.white.opacity(0.08)
    /// Covers the part of the photo outside the crop box.
    public static let cropDim = Color(cgColor: .cropDim)
    /// Curve editor: plot background, grid, neutral reference line and curve colors.
    public static let curveBackground = Color.white.opacity(0.04)
    public static let curveGrid = Color.white.opacity(0.1)
    public static let curveReference = Color.white.opacity(0.25)
    public static let curveTone = Color.white.opacity(0.9)
    public static let curveRed = Color(red: 1, green: 0.32, blue: 0.3)
    public static let curveGreen = Color(red: 0.3, green: 0.85, blue: 0.4)
    public static let curveBlue = Color(red: 0.35, green: 0.55, blue: 1)
    /// Opacity of the hue or brightness strip behind color curves.
    public static let curveSpectrumOpacity = 0.35
    /// OKLCh lightness and chroma of the hue strip behind hue curves.
    public static let curveSpectrumLightness = 0.72
    public static let curveSpectrumChroma = 0.13
    public static let cropBorder = Color.white.opacity(0.9)
    /// Rule-of-thirds lines; stronger while dragging.
    public static let cropGuide = Color.white.opacity(0.3)
    public static let cropGuideActive = Color.white.opacity(0.6)
    public static let cropHandle = Color.white
    public static let chipBackground = Color.white.opacity(0.06)
    public static let chipSelectedBackground = Color.accentColor.opacity(0.25)

    /// Track gradients for parameters whose direction has a color meaning.
    public static let temperatureTrack: [Color] = [
        Color(red: 0.25, green: 0.5, blue: 1), Color(red: 1, green: 0.85, blue: 0.3),
    ]
    public static let tintTrack: [Color] = [
        Color(red: 0.3, green: 0.85, blue: 0.4), Color(red: 0.9, green: 0.35, blue: 0.85),
    ]

    /// Brightness of the hue colors drawn on color wheels and hue tracks: slightly muted so the
    /// controls don't compete with the photo.
    public static let wheelColorBrightness = 0.9
    /// Center of a color wheel: neutral grey, i.e. "no color".
    public static let colorWheelCenter = Color(white: 0.55)
    public static let colorWheelHandle = Color.white
    public static let colorWheelHandleShadow = Color.black.opacity(0.5)
    /// Fine guide lines on a color wheel (crosshair through the center).
    public static let colorWheelGuide = Color.black.opacity(0.18)

    /// Display hues (degrees) of the eight HSL bands: red, orange, yellow, green, aqua, blue,
    /// purple, magenta. Index-based so DesignSystem stays independent of EditModel.
    public static let hslBandHues: [Double] = [0, 28, 55, 120, 180, 220, 270, 310]

    /// Swatch color of HSL band `index` (0 = red … 7 = magenta).
    public static func hslBand(_ index: Int) -> Color {
        wheelHue(hslBandHues[(index % 8 + 8) % 8])
    }

    /// Hue track for HSL band `index`: from the previous band's color through its own to the next.
    public static func hslHueTrack(_ index: Int) -> [Color] {
        [hslBand(index - 1), hslBand(index), hslBand(index + 1)]
    }

    /// Track through the whole color circle (red → yellow → … → red) for hue-in-degrees sliders.
    public static let hueSpectrumTrack: [Color] = stride(from: 0.0, through: 360, by: 30).map { wheelHue($0) }

    /// Saturation track for HSL band `index`: from grey to the band color.
    public static func hslSaturationTrack(_ index: Int) -> [Color] {
        hslSaturationTrack(hue: hslBandHues[(index % 8 + 8) % 8])
    }

    /// Luminance track for HSL band `index`: from a dark to a light version of the band color.
    public static func hslLuminanceTrack(_ index: Int) -> [Color] {
        hslLuminanceTrack(hue: hslBandHues[(index % 8 + 8) % 8])
    }

    /// Half the span of a hue track around a picked color, in degrees (like the distance
    /// between neighbouring bands).
    public static let hslHueTrackSpan = 40.0

    /// Hue track around an arbitrary hue in degrees (picked HSL color ranges).
    public static func hslHueTrack(hue: Double) -> [Color] {
        [wheelHue(hue - hslHueTrackSpan), wheelHue(hue), wheelHue(hue + hslHueTrackSpan)]
    }

    /// Saturation track for a hue in degrees: from grey to the full color.
    public static func hslSaturationTrack(hue: Double) -> [Color] {
        [colorWheelCenter, wheelHue(hue)]
    }

    /// Luminance track for a hue in degrees: from a dark to a light version of the color.
    public static func hslLuminanceTrack(hue: Double) -> [Color] {
        let normalized = (hue.truncatingRemainder(dividingBy: 360) + 360).truncatingRemainder(dividingBy: 360) / 360
        return [
            Color(hue: normalized, saturation: 0.8, brightness: 0.25),
            Color(hue: normalized, saturation: 0.35, brightness: 1),
        ]
    }

    /// Fully saturated color for a hue in degrees (0 = red, 120 = green, 240 = blue).
    public static func wheelHue(_ degrees: Double, saturation: Double = 1) -> Color {
        let normalized = (degrees.truncatingRemainder(dividingBy: 360) + 360).truncatingRemainder(dividingBy: 360) / 360
        return Color(hue: normalized, saturation: saturation, brightness: wheelColorBrightness)
    }
}

extension CGColor {
    public static let canvasBackground = CGColor(gray: 0.043, alpha: 1)
    /// Same as `Color.maskOverlay`; composited into the canvas image by Core Image.
    public static let maskOverlay = CGColor(red: 1, green: 0.231, blue: 0.188, alpha: 0.45)
    /// Covers the part of the photo outside the crop box. The Metal canvas draws the same dim
    /// during the crop zoom, so it lines up with the SwiftUI crop overlay.
    public static let cropDim = CGColor(gray: 0, alpha: 0.6)
    /// Same as `Color.clipHighlights` / `clipShadows`; the canvas clipping overlay (`J`).
    public static let clipHighlights = CGColor(red: 1, green: 0.231, blue: 0.188, alpha: 1)
    public static let clipShadows = CGColor(red: 0.039, green: 0.518, blue: 1, alpha: 1)
}

// MARK: - Typography

extension Font {
    public static let sectionHeader = Font.system(size: 11, weight: .semibold)
    public static let controlLabel = Font.system(size: 13)
    public static let controlValue = Font.system(size: 13).monospacedDigit()
    public static let captionText = Font.system(size: 11)
    public static let emptyStateTitle = Font.system(size: 20, weight: .semibold)
}

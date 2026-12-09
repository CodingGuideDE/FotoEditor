import Foundation

/// The presets that ship with the app (PRODUCT_SPEC.md §8: collections of built-in looks).
///
/// Built-in presets never touch exposure (that belongs to the photo) and change white balance
/// only relatively. IDs are persisted in recipes and must never change.
///
/// How the looks are built, like the presets of other photo apps:
/// - Tone: an RGB curve for the contrast shape, `fade` for matte blacks.
/// - Color separation: red, green and blue curves tint shadows and highlights differently
///   (e.g. a lifted blue curve at black = cool shadows, a lowered one at white = warm highlights).
/// - Palette: HSL moves single colors (greens towards olive or teal, skin kept natural).
/// - Texture: grain for film looks, a vignette where it supports the mood.
public enum BuiltInPresets {
    public static var all: [Preset] {
        natural + film + cinema + creative + blackAndWhite + warm + cool
    }

    public static func preset(id: String) -> Preset? {
        all.first { $0.id == id }
    }

    public static func presets(in collection: PresetCollection) -> [Preset] {
        all.filter { $0.collection == collection }
    }

    // MARK: Helpers

    /// Curve through the given points; x = 0 and x = 1 must be included (CurveAdjustments).
    private static func curve(_ points: (Double, Double)...) -> [CurvePoint] {
        points.map { CurvePoint(x: $0.0, y: $0.1) }
    }

    /// Channel curve through black, middle grey and white: `black` > 0 tints the shadows with
    /// the channel's color, `white` < 1 tints the highlights with its complement.
    private static func channel(_ black: Double, _ middle: Double, _ white: Double) -> [CurvePoint] {
        curve((0, black), (0.5, middle), (1, white))
    }

    /// S curve: deeper shadows, brighter highlights, end points kept.
    private static func sCurve(_ amount: Double) -> [CurvePoint] {
        curve((0, 0), (0.25, 0.25 - amount), (0.75, 0.75 + amount), (1, 1))
    }

    /// Film grain: `amount` with size and roughness (0…100 like the sliders).
    private static func grain(_ amount: Double, size: Double = 25, roughness: Double = 50) -> [ParameterID: Double] {
        [.grainAmount: amount, .grainSize: size, .grainRoughness: roughness]
    }

    /// Every HSL band desaturated: black and white that still separates colors by luminance
    /// (a global saturation of −100 would lose the hue before the HSL stage).
    private static let monochromeBands: [ParameterID: Double] = Dictionary(
        uniqueKeysWithValues: HSLBand.allCases.map { (ParameterID.hsl($0, .saturation), -100.0) })

    /// Monochrome bands plus `values` (and grain).
    private static func monochrome(_ values: [ParameterID: Double]) -> [ParameterID: Double] {
        monochromeBands.merging(values) { $1 }
    }

    // MARK: Natural

    private static var natural: [Preset] {
        [
            Preset(
                id: "natural.clear", title: String(localized: "Clear", bundle: .module), collection: .natural,
                values: [
                    .contrast: 12, .highlights: -25, .shadows: 20, .whites: 8, .blacks: -6, .vibrance: 18,
                    .sharpenAmount: 25,
                ],
                toneCurve: sCurve(0.02)),
            Preset(
                id: "natural.soft", title: String(localized: "Soft", bundle: .module), collection: .natural,
                values: [
                    .contrast: -15, .highlights: -30, .shadows: 20, .saturation: -8, .vibrance: 5,
                    .hslOrangeLuminance: 6, .fade: 15,
                ]),
            Preset(
                id: "natural.vivid", title: String(localized: "Vivid", bundle: .module), collection: .natural,
                values: [
                    .contrast: 18, .blacks: -8, .vibrance: 40, .saturation: 6, .hslGreenSaturation: 8,
                    .hslBlueSaturation: 10,
                ],
                toneCurve: sCurve(0.03)),
            Preset(
                id: "natural.matte", title: String(localized: "Matte", bundle: .module), collection: .natural,
                values: [.contrast: -8, .saturation: -10, .hslGreenSaturation: -15, .fade: 35],
                toneCurve: sCurve(0.02)),
            Preset(
                id: "natural.dramatic", title: String(localized: "Dramatic", bundle: .module), collection: .natural,
                values: [
                    .contrast: 45, .highlights: -60, .shadows: 35, .whites: 15, .blacks: -25, .vibrance: -15,
                    .saturation: -5, .sharpenAmount: 40, .vignetteAmount: -30,
                ],
                toneCurve: sCurve(0.06)),
        ]
    }

    // MARK: Film

    private static var film: [Preset] {
        [
            // Portrait negative film: soft contrast, warm skin, pastel greens, slightly cool shadows.
            Preset(
                id: "film.negative", title: String(localized: "Color Negative", bundle: .module), collection: .film,
                values: [
                    .contrast: -5, .highlights: -15, .saturation: -5, .hslRedSaturation: -5,
                    .hslOrangeSaturation: -8, .hslOrangeLuminance: 8, .hslGreenHue: 20, .hslGreenSaturation: -25,
                    .hslBlueSaturation: -10,
                ].merging(grain(20, size: 30)) { $1 },
                offsets: [.temperature: 4],
                toneCurve: curve((0, 0.04), (0.25, 0.24), (0.75, 0.77), (1, 0.97)),
                channelCurves: [.red: channel(0, 0.52, 1), .blue: channel(0.05, 0.49, 0.94)]),
            // Slide film: rich colors, deep blacks, cool shadows.
            Preset(
                id: "film.slide", title: String(localized: "Slide Film", bundle: .module), collection: .film,
                values: [
                    .contrast: 25, .blacks: -12, .vibrance: 15, .saturation: 18, .hslRedSaturation: 10,
                    .hslGreenSaturation: 10, .hslBlueSaturation: 15,
                ].merging(grain(12, size: 15)) { $1 },
                toneCurve: sCurve(0.05),
                channelCurves: [.blue: channel(0.04, 0.5, 0.97)]),
            Preset(
                id: "film.cinematic", title: String(localized: "Cinematic", bundle: .module), collection: .film,
                values: [
                    .contrast: 15, .highlights: -20, .saturation: -10, .hslOrangeSaturation: 10, .hslBlueHue: -10,
                    .gradingShadowsHue: 195, .gradingShadowsSaturation: 20,
                    .gradingHighlightsHue: 35, .gradingHighlightsSaturation: 15,
                ].merging(grain(15)) { $1 },
                toneCurve: sCurve(0.03),
                channelCurves: [.green: channel(0.03, 0.5, 0.98), .blue: channel(0.08, 0.5, 0.9)]),
            // Old print: yellowed highlights, faded blacks, muted colors.
            Preset(
                id: "film.vintage", title: String(localized: "Vintage", bundle: .module), collection: .film,
                values: [
                    .saturation: -20, .hslGreenHue: -15, .hslGreenSaturation: -20, .hslBlueSaturation: -20,
                    .fade: 25, .vignetteAmount: -15,
                ].merging(grain(35, size: 45, roughness: 60)) { $1 },
                offsets: [.temperature: 6],
                channelCurves: [
                    .red: channel(0.06, 0.53, 0.98), .green: channel(0.04, 0.51, 0.96),
                    .blue: channel(0.1, 0.44, 0.82),
                ]),
            Preset(
                id: "film.faded", title: String(localized: "Faded", bundle: .module), collection: .film,
                values: [.contrast: -20, .saturation: -25, .fade: 45].merging(grain(20)) { $1 },
                channelCurves: [.blue: channel(0.06, 0.5, 0.95)]),
        ]
    }

    // MARK: Cinema

    private static var cinema: [Preset] {
        [
            // Skin and warm tones towards orange, everything cool towards teal.
            Preset(
                id: "cinema.tealOrange", title: String(localized: "Teal & Orange", bundle: .module),
                collection: .cinema,
                values: [
                    .contrast: 20, .highlights: -15, .shadows: 10, .blacks: -10, .vibrance: 10, .saturation: -5,
                    .hslOrangeSaturation: 15, .hslOrangeLuminance: 5, .hslYellowHue: -20, .hslGreenHue: 40,
                    .hslGreenSaturation: -30, .hslAquaHue: 10, .hslBlueHue: -25, .hslBlueSaturation: 10,
                    .gradingShadowsHue: 190, .gradingShadowsSaturation: 25,
                    .gradingHighlightsHue: 35, .gradingHighlightsSaturation: 20, .gradingBalance: -10,
                ].merging(grain(10)) { $1 },
                toneCurve: sCurve(0.04),
                channelCurves: [
                    .red: curve((0, 0), (0.25, 0.23), (0.75, 0.78), (1, 1)), .green: channel(0.04, 0.5, 0.98),
                    .blue: channel(0.09, 0.5, 0.88),
                ]),
            // Skipping the bleach in film development: silver stays, colors go flat and harsh.
            Preset(
                id: "cinema.bleachBypass", title: String(localized: "Bleach Bypass", bundle: .module),
                collection: .cinema,
                values: [
                    .contrast: 45, .highlights: -20, .shadows: -10, .whites: 10, .blacks: -20, .vibrance: -10,
                    .saturation: -45, .sharpenAmount: 40, .vignetteAmount: -20,
                ].merging(grain(25, roughness: 65)) { $1 },
                toneCurve: sCurve(0.07),
                channelCurves: [.blue: channel(0.03, 0.5, 0.97)]),
            Preset(
                id: "cinema.desert", title: String(localized: "Desert", bundle: .module), collection: .cinema,
                values: [
                    .contrast: 10, .saturation: -15, .hslOrangeSaturation: 10, .hslYellowHue: -25,
                    .hslGreenHue: -40, .hslGreenSaturation: -50, .hslAquaSaturation: -40, .hslBlueSaturation: -40,
                    .hslBlueLuminance: -10, .gradingMidtonesHue: 35, .gradingMidtonesSaturation: 15, .fade: 10,
                ].merging(grain(15)) { $1 },
                offsets: [.temperature: 10],
                channelCurves: [.red: channel(0.02, 0.53, 1), .blue: channel(0.02, 0.45, 0.88)]),
            Preset(
                id: "cinema.neonNight", title: String(localized: "Neon Night", bundle: .module),
                collection: .cinema,
                values: [
                    .contrast: 25, .blacks: -15, .vibrance: 30, .hslBlueHue: 20, .hslBlueSaturation: 25,
                    .hslPurpleSaturation: 30, .hslMagentaSaturation: 25,
                    .gradingShadowsHue: 230, .gradingShadowsSaturation: 25,
                    .gradingHighlightsHue: 320, .gradingHighlightsSaturation: 20, .vignetteAmount: -25,
                ].merging(grain(20)) { $1 },
                offsets: [.temperature: -10, .tint: 10],
                channelCurves: [
                    .red: channel(0.03, 0.5, 1), .green: channel(0, 0.47, 0.95), .blue: channel(0.1, 0.52, 1),
                ]),
            // The classic film trick: a daylight shot graded dark and blue to read as night.
            Preset(
                id: "cinema.dayForNight", title: String(localized: "Day for Night", bundle: .module),
                collection: .cinema,
                values: [
                    .highlights: -60, .whites: -40, .shadows: -20, .saturation: -35,
                    .gradingShadowsHue: 220, .gradingShadowsSaturation: 30,
                    .gradingMidtonesHue: 215, .gradingMidtonesSaturation: 20, .vignetteAmount: -30,
                ].merging(grain(20)) { $1 },
                offsets: [.temperature: -30],
                toneCurve: curve((0, 0), (0.5, 0.32), (1, 0.7)),
                channelCurves: [.blue: channel(0.06, 0.53, 1)]),
            Preset(
                id: "cinema.blockbuster", title: String(localized: "Blockbuster", bundle: .module),
                collection: .cinema,
                values: [
                    .contrast: 30, .highlights: -35, .shadows: 30, .hslOrangeSaturation: 10,
                    .hslBlueLuminance: -15, .gradingShadowsHue: 205, .gradingShadowsSaturation: 15,
                    .gradingHighlightsHue: 40, .gradingHighlightsSaturation: 10, .sharpenAmount: 30,
                    .vignetteAmount: -15,
                ].merging(grain(10)) { $1 },
                toneCurve: sCurve(0.03),
                channelCurves: [.blue: channel(0.05, 0.5, 0.93)]),
        ]
    }

    // MARK: Creative

    private static var creative: [Preset] {
        [
            // Slide film developed as negative: blue-green shadows, yellow highlights, hard contrast.
            Preset(
                id: "creative.crossProcess", title: String(localized: "Cross Process", bundle: .module),
                collection: .creative,
                values: [
                    .contrast: 15, .saturation: 15, .hslRedHue: 10, .hslGreenHue: 30, .hslBlueHue: -20,
                ].merging(grain(15)) { $1 },
                channelCurves: [
                    .red: curve((0, 0), (0.3, 0.22), (0.7, 0.8), (1, 1)),
                    .green: curve((0, 0.02), (0.3, 0.26), (0.7, 0.78), (1, 1)),
                    .blue: channel(0.2, 0.47, 0.75),
                ]),
            Preset(
                id: "creative.moody", title: String(localized: "Dark & Moody", bundle: .module),
                collection: .creative,
                values: [
                    .contrast: 15, .highlights: -45, .shadows: -10, .whites: -15, .saturation: -15,
                    .hslOrangeSaturation: -10, .hslGreenHue: 25, .hslGreenSaturation: -40,
                    .hslGreenLuminance: -25, .hslBlueSaturation: -25, .hslBlueLuminance: -15, .fade: 20,
                    .vignetteAmount: -30,
                ].merging(grain(15)) { $1 },
                channelCurves: [.green: channel(0.02, 0.5, 0.98), .blue: channel(0.05, 0.5, 0.95)]),
            Preset(
                id: "creative.airy", title: String(localized: "Light & Airy", bundle: .module),
                collection: .creative,
                values: [
                    .contrast: -15, .highlights: -15, .shadows: 50, .whites: 20, .blacks: 15, .vibrance: 10,
                    .saturation: -12, .hslOrangeLuminance: 12, .hslYellowSaturation: -20, .hslGreenHue: 15,
                    .hslGreenSaturation: -30, .hslBlueLuminance: 15,
                ],
                offsets: [.temperature: 2],
                toneCurve: curve((0, 0.03), (0.5, 0.62), (1, 1)),
                channelCurves: [.blue: channel(0.02, 0.51, 1)]),
            Preset(
                id: "creative.pastel", title: String(localized: "Pastel", bundle: .module),
                collection: .creative,
                values: [
                    .contrast: -25, .highlights: -10, .shadows: 35, .whites: 10, .saturation: -15, .vibrance: 10,
                    .hslRedLuminance: 20, .hslOrangeLuminance: 15, .hslYellowLuminance: 20,
                    .hslGreenHue: 20, .hslGreenLuminance: 20, .hslBlueLuminance: 20, .hslPurpleLuminance: 20,
                    .hslMagentaLuminance: 20, .fade: 20,
                ],
                toneCurve: curve((0, 0.04), (0.5, 0.62), (1, 1)),
                channelCurves: [.red: channel(0.06, 0.52, 1), .blue: channel(0.08, 0.51, 0.98)]),
            // Seventies print: faded, warm, greenish shadows, muted blues, coarse grain.
            Preset(
                id: "creative.retro", title: String(localized: "Retro", bundle: .module), collection: .creative,
                values: [
                    .contrast: -5, .saturation: -10, .hslRedHue: 10, .hslOrangeSaturation: 15, .hslGreenHue: -25,
                    .hslGreenSaturation: -25, .hslBlueHue: -15, .hslBlueSaturation: -30, .fade: 25,
                    .vignetteAmount: -20,
                ].merging(grain(40, size: 50, roughness: 70)) { $1 },
                offsets: [.temperature: 8],
                channelCurves: [
                    .red: channel(0.08, 0.55, 0.97), .green: channel(0.06, 0.5, 0.93),
                    .blue: channel(0.12, 0.42, 0.78),
                ]),
            // Deep teal-green foliage.
            Preset(
                id: "creative.evergreen", title: String(localized: "Evergreen", bundle: .module),
                collection: .creative,
                values: [
                    .contrast: 10, .hslYellowHue: 25, .hslYellowSaturation: -20, .hslGreenHue: 35,
                    .hslGreenSaturation: -15, .hslGreenLuminance: -20, .hslAquaLuminance: -10, .fade: 15,
                ].merging(grain(10)) { $1 },
                channelCurves: [.green: channel(0.03, 0.5, 0.97), .blue: channel(0.04, 0.5, 0.93)]),
        ]
    }

    // MARK: Black & White

    private static var blackAndWhite: [Preset] {
        [
            Preset(
                id: "bw.neutral", title: String(localized: "Neutral", bundle: .module), collection: .blackAndWhite,
                values: monochrome([.contrast: 10]), toneCurve: sCurve(0.02)),
            Preset(
                id: "bw.contrast", title: String(localized: "High Contrast", bundle: .module),
                collection: .blackAndWhite,
                values: monochrome([.contrast: 40, .blacks: -15, .whites: 15].merging(grain(20)) { $1 }),
                toneCurve: sCurve(0.05)),
            // Like a red filter on black and white film: skin and warm tones lighter, blue sky darker.
            Preset(
                id: "bw.redFilter", title: String(localized: "Red Filter", bundle: .module),
                collection: .blackAndWhite,
                values: monochrome(
                    [
                        .contrast: 15, .hslRedLuminance: 30, .hslOrangeLuminance: 25, .hslYellowLuminance: 10,
                        .hslGreenLuminance: -10, .hslAquaLuminance: -20, .hslBlueLuminance: -40,
                    ].merging(grain(15)) { $1 })),
            Preset(
                id: "bw.soft", title: String(localized: "Soft B&W", bundle: .module), collection: .blackAndWhite,
                values: monochrome(
                    [.contrast: -20, .highlights: -20, .shadows: 20, .fade: 20].merging(grain(10)) { $1 })),
            // Toned print: cool, purple-ish shadows and warm highlights (color grading works on grey).
            Preset(
                id: "bw.selenium", title: String(localized: "Selenium", bundle: .module), collection: .blackAndWhite,
                values: monochrome(
                    [
                        .contrast: 10, .gradingShadowsHue: 280, .gradingShadowsSaturation: 15,
                        .gradingHighlightsHue: 40, .gradingHighlightsSaturation: 10,
                    ].merging(grain(15)) { $1 })),
            Preset(
                id: "bw.noir", title: String(localized: "Noir", bundle: .module), collection: .blackAndWhite,
                values: monochrome(
                    [
                        .contrast: 55, .highlights: -10, .whites: 20, .blacks: -30, .sharpenAmount: 30,
                        .vignetteAmount: -40,
                    ].merging(grain(35, size: 40, roughness: 60)) { $1 }),
                toneCurve: sCurve(0.08)),
            Preset(
                id: "bw.sepia", title: String(localized: "Sepia", bundle: .module), collection: .blackAndWhite,
                values: monochrome(
                    [
                        .contrast: 5, .gradingMidtonesHue: 35, .gradingMidtonesSaturation: 35,
                        .gradingShadowsHue: 25, .gradingShadowsSaturation: 20, .fade: 15,
                    ].merging(grain(20, size: 35)) { $1 })),
            // Like infrared film: foliage glows white, blue sky turns almost black.
            Preset(
                id: "bw.infrared", title: String(localized: "Infrared", bundle: .module),
                collection: .blackAndWhite,
                values: monochrome(
                    [
                        .contrast: 35, .whites: 15, .blacks: -10, .hslYellowLuminance: 80, .hslGreenLuminance: 100,
                        .hslAquaLuminance: -60, .hslBlueLuminance: -100, .hslPurpleLuminance: -40,
                    ].merging(grain(30, size: 40)) { $1 }),
                toneCurve: sCurve(0.05)),
        ]
    }

    // MARK: Warm

    private static var warm: [Preset] {
        [
            Preset(
                id: "warm.goldenHour", title: String(localized: "Golden Hour", bundle: .module), collection: .warm,
                values: [
                    .highlights: -15, .shadows: 10, .vibrance: 15, .hslOrangeSaturation: 10,
                    .gradingHighlightsHue: 40, .gradingHighlightsSaturation: 15,
                ],
                offsets: [.temperature: 20, .tint: 4],
                channelCurves: [.red: channel(0.02, 0.52, 1), .blue: channel(0, 0.47, 0.9)]),
            Preset(
                id: "warm.summer", title: String(localized: "Summer", bundle: .module), collection: .warm,
                values: [
                    .contrast: 12, .shadows: 20, .vibrance: 30, .hslOrangeSaturation: 10, .hslYellowSaturation: 15,
                    .hslAquaSaturation: 20, .hslBlueSaturation: 15, .hslBlueHue: -10,
                ],
                offsets: [.temperature: 15],
                toneCurve: curve((0, 0.02), (0.5, 0.56), (1, 1)),
                channelCurves: [.blue: channel(0, 0.48, 0.92)]),
            // Greens towards yellow, yellows towards orange: autumn foliage.
            Preset(
                id: "warm.autumn", title: String(localized: "Autumn", bundle: .module), collection: .warm,
                values: [
                    .contrast: 10, .hslOrangeHue: -5, .hslOrangeSaturation: 20, .hslYellowHue: -10,
                    .hslYellowSaturation: 15, .hslGreenHue: -20, .hslGreenSaturation: -15,
                ].merging(grain(10)) { $1 },
                offsets: [.temperature: 10],
                channelCurves: [.red: channel(0.03, 0.52, 1), .blue: channel(0, 0.48, 0.92)]),
            Preset(
                id: "warm.candlelight", title: String(localized: "Candlelight", bundle: .module), collection: .warm,
                values: [
                    .highlights: -20, .saturation: -10, .gradingMidtonesHue: 35, .gradingMidtonesSaturation: 15,
                    .fade: 15, .vignetteAmount: -20,
                ].merging(grain(15)) { $1 },
                offsets: [.temperature: 25],
                channelCurves: [.red: channel(0.04, 0.53, 1)]),
        ]
    }

    // MARK: Cool

    private static var cool: [Preset] {
        [
            Preset(
                id: "cool.winter", title: String(localized: "Winter", bundle: .module), collection: .cool,
                values: [
                    .highlights: -10, .whites: 15, .shadows: 10, .saturation: -20, .hslBlueLuminance: 10,
                    .hslOrangeSaturation: -15, .hslGreenSaturation: -25,
                ],
                offsets: [.temperature: -25],
                toneCurve: curve((0, 0.02), (0.5, 0.54), (1, 1)),
                channelCurves: [.blue: channel(0.07, 0.55, 1), .red: channel(0, 0.47, 0.96)]),
            Preset(
                id: "cool.nordic", title: String(localized: "Nordic", bundle: .module), collection: .cool,
                values: [
                    .contrast: -10, .saturation: -25, .hslGreenHue: 15, .hslGreenSaturation: -30,
                    .hslBlueSaturation: -20, .fade: 25,
                ].merging(grain(10)) { $1 },
                offsets: [.temperature: -8],
                channelCurves: [.blue: channel(0.05, 0.51, 0.97)]),
            Preset(
                id: "cool.midnight", title: String(localized: "Midnight", bundle: .module), collection: .cool,
                values: [
                    .contrast: 20, .blacks: -10, .highlights: -20, .gradingShadowsHue: 230,
                    .gradingShadowsSaturation: 20, .vignetteAmount: -20,
                ].merging(grain(15)) { $1 },
                offsets: [.temperature: -20, .tint: 5],
                channelCurves: [.blue: channel(0.08, 0.52, 0.97), .red: channel(0, 0.47, 0.95)]),
            Preset(
                id: "cool.coolLight", title: String(localized: "Cool Light", bundle: .module), collection: .cool,
                values: [.highlights: -10, .whites: 10, .shadows: 10, .vibrance: 10, .hslAquaSaturation: 10],
                offsets: [.temperature: -18],
                channelCurves: [.blue: channel(0.03, 0.53, 1), .red: channel(0, 0.49, 0.98)]),
        ]
    }
}

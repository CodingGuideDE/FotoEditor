import CoreImage
import CoreImage.CIFilterBuiltins
import EditModel

/// One step of the fixed render order (docs/ARCHITECTURE.md §4.1).
/// Stages are pure functions of the recipe and their input image.
protocol RenderStage: Sendable {
    func apply(to image: CIImage, recipe: EditRecipe) -> CIImage
}

/// Builds the Core Image graph for a recipe. Building the graph is cheap;
/// pixels are only computed when the result is rendered.
public struct RenderPipeline: Sendable {
    private let stages: [any RenderStage] = [
        // 1. Source is provided by the caller (decoded, oriented).
        // 2. Geometry – M3
        WhiteBalanceStage(),
        LightStage(),
        ColorStage(),
    ]

    public init() {}

    public func apply(_ recipe: EditRecipe, to source: CIImage) -> CIImage {
        stages.reduce(source) { image, stage in stage.apply(to: image, recipe: recipe) }
    }
}

// MARK: - Stages

struct WhiteBalanceStage: RenderStage {
    // TODO(M1): for RAW, apply white balance in CIRAWFilter (neutralTemperature/neutralTint) instead.
    func apply(to image: CIImage, recipe: EditRecipe) -> CIImage {
        guard !recipe.color.isWhiteBalanceNeutral else { return image }
        let wb = ParameterMapping.whiteBalance(recipe.color)
        let filter = CIFilter.temperatureAndTint()
        filter.inputImage = image
        filter.neutral = CIVector(x: ParameterMapping.WhiteBalance.referenceTemperature, y: 0)
        filter.targetNeutral = CIVector(x: wb.targetTemperature, y: wb.targetTint)
        return filter.outputImage ?? image
    }
}

struct LightStage: RenderStage {
    func apply(to image: CIImage, recipe: EditRecipe) -> CIImage {
        guard !recipe.light.isNeutral else { return image }
        let tone = ParameterMapping.tone(recipe.light)
        var result = image
        if tone.exposureEV != 0 {
            let exposure = CIFilter.exposureAdjust()
            exposure.inputImage = result
            exposure.ev = Float(tone.exposureEV)
            result = exposure.outputImage ?? result
        }
        let toneIsNeutral = [tone.contrast, tone.highlights, tone.shadows, tone.whites, tone.blacks].allSatisfy { $0 == 0 }
        if !toneIsNeutral {
            result = ToneKernel.apply(tone, to: result)
        }
        return result
    }
}

struct ColorStage: RenderStage {
    func apply(to image: CIImage, recipe: EditRecipe) -> CIImage {
        let color = ParameterMapping.color(recipe.color)
        var result = image
        if color.vibranceAmount != 0 {
            let vibrance = CIFilter.vibrance()
            vibrance.inputImage = result
            vibrance.amount = Float(color.vibranceAmount)
            result = vibrance.outputImage ?? result
        }
        if color.saturation != 1 {
            let controls = CIFilter.colorControls()
            controls.inputImage = result
            controls.saturation = Float(color.saturation)
            controls.brightness = 0
            controls.contrast = 1
            result = controls.outputImage ?? result
        }
        return result
    }
}

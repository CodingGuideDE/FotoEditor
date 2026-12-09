import CoreImage
import EditModel

/// Stage 7 (ARCHITECTURE.md §4.1): tone curves (RGB, then R/G/B), then the color curves.
struct CurvesStage: RenderStage {
    func apply(to image: CIImage, recipe: EditRecipe) -> CIImage {
        guard !recipe.curves.isNeutral else { return image }
        return CurvesKernel.apply(ParameterMapping.curves(recipe.curves), to: image)
    }
}

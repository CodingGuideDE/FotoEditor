import CoreImage
import CoreImage.CIFilterBuiltins
import EditModel

/// Stage 11 (ARCHITECTURE.md §4.1): noise reduction, then sharpening (sharpening noise would
/// amplify it). Radii are given in original pixels and multiplied by `renderScale`.
// SPEC: For RAW, ARCHITECTURE.md §4.1 puts noise reduction and sharpening into CIRAWFilter at
// decode time. That would re-decode on every slider move; for now RAW uses the same Core Image
// path as other formats.
enum DetailStage {
    static func apply(to image: CIImage, recipe: EditRecipe, renderScale: CGFloat) -> CIImage {
        guard recipe.detail.hasVisibleEffect else { return image }
        let detail = ParameterMapping.detail(recipe.detail)
        let extent = image.extent
        var result = image

        if detail.luminanceNoiseLevel > 0 {
            let filter = CIFilter.noiseReduction()
            filter.inputImage = result.clampedToExtent()
            filter.noiseLevel = Float(detail.luminanceNoiseLevel)
            filter.sharpness = 0
            result = (filter.outputImage ?? result).cropped(to: extent)
        }
        if detail.colorNoiseRadius > 0 {
            let radius = detail.colorNoiseRadius * renderScale
            if radius >= 0.5 {
                let blurred = result.clampedToExtent().applyingGaussianBlur(sigma: radius).cropped(to: extent)
                result = DetailKernels.chromaMerge(original: result, blurred: blurred)
            }
        }
        if detail.sharpness > 0 {
            let filter = CIFilter.sharpenLuminance()
            filter.inputImage = result.clampedToExtent()
            filter.sharpness = Float(detail.sharpness)
            filter.radius = Float(max(detail.sharpenRadius * renderScale, 0.1))
            let sharpened = (filter.outputImage ?? result).cropped(to: extent)
            result = DetailKernels.sharpenMask(
                original: result, sharpened: sharpened, threshold: detail.maskingThreshold)
        }
        return result
    }
}

/// Stage 12 over the final (cropped) frame: fade, vignette, then grain on top (like film grain,
/// which sits in the print, not in the scene).
enum EffectsStage {
    static func apply(to image: CIImage, recipe: EditRecipe) -> CIImage {
        let effects = recipe.effects
        guard effects.hasVisibleEffect else { return image }
        var result = image
        if effects.fade > 0 {
            result = EffectKernels.fade(ParameterMapping.fade(effects), to: result)
        }
        if effects.vignetteAmount != 0 {
            result = VignetteKernel.apply(ParameterMapping.vignette(effects), to: result)
        }
        if effects.grainAmount > 0 {
            result = EffectKernels.grain(ParameterMapping.grain(effects), to: result)
        }
        return result
    }
}

/// Swift wrappers for the kernels in Shaders/Effects.metal.
enum EffectKernels {
    static let fadeKernel: CIColorKernel? = KernelLibrary.colorKernel(named: "fotoFade")
    static let grainKernel: CIColorKernel? = KernelLibrary.colorKernel(named: "fotoGrain")

    static func fade(_ fade: ParameterMapping.Fade, to image: CIImage) -> CIImage {
        guard let kernel = fadeKernel else {
            KernelLibrary.logger.fault("fotoFade kernel unavailable – fade skipped")
            return image
        }
        return kernel.apply(extent: image.extent, arguments: [image, Float(fade.lift), Float(fade.drop)]) ?? image
    }

    /// Two layers of smoothed white noise anchored to the frame's origin: a fine one and, for
    /// rough grain, a coarser one. Deterministic, so the grain never flickers between renders.
    static func grain(_ grain: ParameterMapping.Grain, to image: CIImage) -> CIImage {
        guard let kernel = grainKernel,
            let random = CIFilter(name: "CIRandomGenerator")?.outputImage
        else {
            KernelLibrary.logger.fault("fotoGrain kernel unavailable – grain skipped")
            return image
        }
        let extent = image.extent
        let cell = max(extent.width, extent.height) * grain.sizeFraction
        // Grains smaller than a pixel average out on screen: weaker, like viewing film from afar.
        let visibility = min(cell, 1)
        let softness = 0.6 - 0.35 * grain.roughness  // blur in cells: rough grain is crisper
        let fine = noiseLayer(random, cell: cell, softness: softness, origin: extent.origin, extent: extent)
        let coarse = noiseLayer(
            random.transformed(by: CGAffineTransform(translationX: 517, y: 263)), cell: cell * 2.5,
            softness: 0.6, origin: extent.origin, extent: extent)
        let arguments: [Any] = [
            image, fine.image, coarse.image,
            Float(grain.amplitude * visibility * fine.gain),
            Float(grain.amplitude * visibility * coarse.gain * grain.roughness * 0.8),
        ]
        return kernel.apply(extent: extent, arguments: arguments) ?? image
    }

    /// Uniform noise enlarged to `cell` pixels and blurred by `softness` cells, with the gain that
    /// brings its standard deviation back to that of the raw noise (≈ 0.29).
    private static func noiseLayer(
        _ random: CIImage, cell: CGFloat, softness: CGFloat, origin: CGPoint, extent: CGRect
    ) -> (image: CIImage, gain: Double) {
        let size = max(cell, 1)
        var noise = random.transformed(
            by: CGAffineTransform(scaleX: size, y: size).concatenating(
                CGAffineTransform(translationX: origin.x, y: origin.y)))
        let sigma = softness * size
        if sigma >= 0.3 {
            noise = noise.applyingGaussianBlur(sigma: sigma)
        }
        // Gaussian blur of white noise with σ cells keeps 1 / (2√π σ) of its deviation;
        // bilinear enlargement keeps about 2/3.
        let sigmaInCells = Double(softness)
        let blurLoss = sigmaInCells * size >= 0.3 ? min(1, 1 / (2 * Double.pi.squareRoot() * sigmaInCells)) : 1
        let interpolationLoss = size > 1 ? 2.0 / 3 : 1
        return (noise.cropped(to: extent), 1 / (blurLoss * interpolationLoss))
    }
}

// MARK: - Kernels

/// Swift wrappers for the kernels in Shaders/Detail.metal.
enum DetailKernels {
    static let chromaMergeKernel: CIColorKernel? = KernelLibrary.colorKernel(named: "fotoChromaMerge")
    static let sharpenMaskKernel: CIColorKernel? = KernelLibrary.colorKernel(named: "fotoSharpenMask")

    static func chromaMerge(original: CIImage, blurred: CIImage) -> CIImage {
        guard let kernel = chromaMergeKernel else {
            KernelLibrary.logger.fault("fotoChromaMerge kernel unavailable – colour noise reduction skipped")
            return original
        }
        return kernel.apply(extent: original.extent, arguments: [original, blurred]) ?? original
    }

    static func sharpenMask(original: CIImage, sharpened: CIImage, threshold: Double) -> CIImage {
        guard let kernel = sharpenMaskKernel else {
            KernelLibrary.logger.fault("fotoSharpenMask kernel unavailable – sharpening masking skipped")
            return sharpened
        }
        return kernel.apply(extent: original.extent, arguments: [original, sharpened, Float(threshold)]) ?? sharpened
    }
}

/// Swift wrapper for the `fotoVignette` kernel (Shaders/Vignette.metal).
enum VignetteKernel {
    static let kernel: CIColorKernel? = KernelLibrary.colorKernel(named: "fotoVignette")

    static func apply(_ vignette: ParameterMapping.Vignette, to image: CIImage) -> CIImage {
        guard let kernel else {
            KernelLibrary.logger.fault("fotoVignette kernel unavailable – vignette skipped")
            return image
        }
        let extent = image.extent
        let arguments: [Any] = [
            image,
            CIVector(x: extent.midX, y: extent.midY),
            CIVector(x: extent.width / 2, y: extent.height / 2),
            Float(vignette.amount), Float(vignette.start), Float(vignette.width), Float(vignette.roundness),
        ]
        return kernel.apply(extent: extent, arguments: arguments) ?? image
    }
}

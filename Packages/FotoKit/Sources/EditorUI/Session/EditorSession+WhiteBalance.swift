import CoreGraphics
import EditModel
import Foundation
import RenderEngine

/// White balance tools of the Color panel: pipette, presets (As Shot, Auto, light sources for
/// RAW) and Kelvin display. All of them only set `color.temperature` and `color.tint`; each is
/// one undo step. Estimating runs off the main actor (`WhiteBalanceSolver`).
extension EditorSession {
    /// Any pipette that waits for a click on the photo.
    public var isPickingFromCanvas: Bool { isPickingHSLColor || isPickingWhiteBalance }

    /// Ends whichever pipette is active (Esc).
    public func cancelCanvasPick() {
        isPickingHSLColor = false
        isPickingWhiteBalance = false
    }

    /// The camera's white balance in Kelvin for RAW files, `nil` otherwise.
    public var asShotTemperature: Double? { source?.asShotTemperature }

    /// Presets offered for this photo.
    public var whiteBalancePresets: [WhiteBalancePreset] {
        WhiteBalancePreset.available(asShotTemperature: asShotTemperature)
    }

    /// The preset matching the current white balance, `nil` for a custom one.
    public var currentWhiteBalancePreset: WhiteBalancePreset? {
        let current = WhiteBalanceSolver.Result(temperature: recipe.color.temperature, tint: recipe.color.tint)
        if current.temperature == 0, current.tint == 0 { return .asShot }
        if let autoWhiteBalance, autoWhiteBalance == current { return .auto }
        guard let asShot = asShotTemperature, current.tint == 0 else { return nil }
        return whiteBalancePresets.first { preset in
            guard let kelvin = preset.kelvin else { return false }
            return abs(ParameterMapping.Kelvin.temperature(forKelvin: kelvin, asShot: asShot) - current.temperature)
                < 0.05
        }
    }

    /// Slider text for the temperature: Kelvin for RAW ("5450 K"), otherwise the relative value.
    public func temperatureText(_ value: Double) -> String? {
        guard let asShot = asShotTemperature else { return nil }
        let kelvin = ParameterMapping.Kelvin.display(
            ParameterMapping.Kelvin.kelvin(forTemperature: value, asShot: asShot))
        return kelvin.formatted(.number.precision(.fractionLength(0)).grouping(.never)) + " K"
    }

    /// Applies a preset. `auto` is estimated from the photo first.
    public func applyWhiteBalancePreset(_ preset: WhiteBalancePreset, actionName: String) async {
        isPickingWhiteBalance = false
        switch preset {
        case .asShot:
            setWhiteBalance(WhiteBalanceSolver.Result(temperature: 0, tint: 0), actionName: actionName)
        case .auto:
            guard let source else { return }
            guard let result = await WhiteBalanceSolver.auto(recipe: recipe, source: source) else { return }
            autoWhiteBalance = result
            setWhiteBalance(result, actionName: actionName)
        default:
            guard let kelvin = preset.kelvin, let asShot = asShotTemperature else { return }
            let temperature = ParameterMapping.Kelvin.temperature(forKelvin: kelvin, asShot: asShot)
            // SPEC: Light-source presets keep the tint neutral; the spec names no tint per preset.
            setWhiteBalance(WhiteBalanceSolver.Result(temperature: temperature, tint: 0), actionName: actionName)
        }
    }

    /// Sets white balance so the photo is neutral grey at `point` (Core Image coordinates of
    /// `displayImage`). Ends the pipette; a click outside the photo or on black changes nothing.
    /// While a mask is edited it sets that mask's local white balance instead
    /// (EditorSession+MaskWhiteBalance).
    public func pickWhiteBalance(at point: CGPoint, actionName: String) async {
        if let maskID = targetMaskID {
            await pickMaskWhiteBalance(maskID, at: point, actionName: actionName)
            return
        }
        isPickingWhiteBalance = false
        guard let source else { return }
        guard let result = await WhiteBalanceSolver.picked(recipe: recipe, source: source, at: point) else { return }
        setWhiteBalance(result, actionName: actionName)
    }

    private func setWhiteBalance(_ result: WhiteBalanceSolver.Result, actionName: String) {
        let before = recipe
        isShowingOriginal = false
        recipe[.temperature] = result.temperature
        recipe[.tint] = result.tint
        registerUndo(restoring: before, actionName: actionName)
    }
}

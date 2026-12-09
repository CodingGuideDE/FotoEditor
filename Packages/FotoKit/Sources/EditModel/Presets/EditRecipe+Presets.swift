import Foundation

/// Applying presets (ARCHITECTURE.md §3.3): every parameter the preset changes is interpolated
/// linearly between its value before the preset (`base`) and the preset's value; above 100 %
/// it is extrapolated and clamped to the parameter's range.
extension EditRecipe {
    /// The recipe with `preset` applied at `intensity` (0…150).
    ///
    /// If another preset is applied and still untouched, it is replaced: the new preset starts
    /// from the state before the first one, so presets never stack. If the user has changed its
    /// values since, those changes are kept as the new starting point.
    ///
    /// `catalog` is where the previously applied preset is looked up (built-in presets by default;
    /// later also the user's own).
    public func applying(_ preset: Preset, intensity: Double, catalog: [Preset] = BuiltInPresets.all) -> EditRecipe {
        var result = withoutIntactLook(catalog: catalog + [preset])
        let range = LookReference.intensityRange
        let t = min(max(intensity, range.lowerBound), range.upperBound) / 100

        var base: [String: Double] = [:]
        for parameter in preset.parameters {
            base[parameter.rawValue] = result[parameter]
        }
        var baseCurves: [String: [CurvePoint]] = [:]
        for channel in preset.curves.keys {
            baseCurves[channel.rawValue] = result.curves[channel]
        }
        result.setInterpolated(preset, base: base, t: t)
        result.look = LookReference(
            presetID: preset.id, intensity: intensity, baseValues: base, baseCurves: baseCurves)
        return result
    }

    /// The recipe as it was before the applied preset (if it is still untouched); otherwise the
    /// recipe unchanged except that it no longer references the preset.
    public func removingLook(catalog: [Preset] = BuiltInPresets.all) -> EditRecipe {
        withoutIntactLook(catalog: catalog)
    }

    /// The applied preset, if its values have not been changed since. Only then can its
    /// intensity be changed without overwriting the user's edits.
    public func intactLook(in presets: [Preset] = BuiltInPresets.all) -> (preset: Preset, intensity: Double)? {
        guard let look, let preset = presets.first(where: { $0.id == look.presetID }) else { return nil }
        var expected = self
        expected.setInterpolated(preset, base: look.baseValues, t: look.intensity / 100)
        for parameter in preset.parameters where abs(self[parameter] - expected[parameter]) > 1e-9 {
            return nil
        }
        for channel in preset.curves.keys where curves[channel] != expected.curves[channel] {
            return nil
        }
        return (preset, look.intensity)
    }

    // MARK: Private

    private func withoutIntactLook(catalog: [Preset]) -> EditRecipe {
        var result = self
        if let look, intactLook(in: catalog) != nil {
            for (raw, value) in look.baseValues {
                if let parameter = ParameterID(rawValue: raw) { result[parameter] = value }
            }
            for (raw, curve) in look.baseCurves {
                if let channel = CurveChannel(rawValue: raw) { result.curves[channel] = curve }
            }
        }
        result.look = nil
        return result
    }

    /// Sets every parameter of `preset` to `base + t · (target − base)`.
    private mutating func setInterpolated(_ preset: Preset, base: [String: Double], t: Double) {
        for parameter in preset.parameters {
            let from = base[parameter.rawValue] ?? self[parameter]
            let target = preset.values[parameter] ?? from + (preset.offsets[parameter] ?? 0)
            if let wheel = parameter.wheelTarget, wheel.component == .hue {
                self[parameter] = Self.interpolatedHue(
                    from: from, to: target, t: t,
                    fromIsVisible: (base[ParameterID.grading(wheel.wheel, .saturation).rawValue]
                        ?? self[.grading(wheel.wheel, .saturation)]) > 0)
            } else {
                self[parameter] = from + t * (target - from)  // the subscript clamps to the range
            }
        }
        for (channel, curve) in preset.curves {
            curves[channel] = Self.interpolatedCurve(curve, t: t)
        }
    }

    /// Hue is an angle: interpolate the short way round. A wheel without saturation has no
    /// visible hue, so it takes the preset's hue at once instead of sweeping through colors.
    static func interpolatedHue(from: Double, to: Double, t: Double, fromIsVisible: Bool) -> Double {
        guard fromIsVisible else { return to }
        let difference = (to - from + 540).truncatingRemainder(dividingBy: 360) - 180
        let value = (from + t * difference).truncatingRemainder(dividingBy: 360)
        return value < 0 ? value + 360 : value
    }

    /// The preset's curve scaled towards the diagonal: 0 = straight, 1 = preset, 1.5 = stronger.
    // SPEC: An existing custom curve is replaced, not blended, by a preset that has a curve for that channel;
    // blending two control point sets has no well-defined result.
    static func interpolatedCurve(_ curve: [CurvePoint], t: Double) -> [CurvePoint] {
        curve.map { point in
            CurvePoint(x: point.x, y: min(max(point.x + t * (point.y - point.x), 0), 1))
        }
    }
}

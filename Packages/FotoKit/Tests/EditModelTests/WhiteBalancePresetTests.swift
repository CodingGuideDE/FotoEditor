import EditModel
import Testing

struct WhiteBalancePresetTests {
    @Test func kelvinRoundTrips() {
        for kelvin in [2850.0, 3800, 5500, 6500, 7500] {
            let value = ParameterMapping.Kelvin.temperature(forKelvin: kelvin, asShot: 5000)
            #expect(abs(ParameterMapping.Kelvin.kelvin(forTemperature: value, asShot: 5000) - kelvin) < 1e-6)
        }
    }

    @Test func asShotIsZeroAndHigherKelvinIsWarmer() {
        #expect(ParameterMapping.Kelvin.temperature(forKelvin: 5000, asShot: 5000) == 0)
        // Like other editors: a higher Kelvin value makes the photo warmer, as does a positive
        // relative temperature.
        #expect(ParameterMapping.Kelvin.temperature(forKelvin: 7500, asShot: 5000) > 0)
        #expect(ParameterMapping.Kelvin.temperature(forKelvin: 2850, asShot: 5000) < 0)
    }

    @Test func kelvinOutsideTheRangeIsClamped() {
        let range = ParameterDescriptor.descriptor(for: .temperature).range
        #expect(ParameterMapping.Kelvin.temperature(forKelvin: 50000, asShot: 5000) == range.upperBound)
        #expect(ParameterMapping.Kelvin.temperature(forKelvin: 1000, asShot: 5000) == range.lowerBound)
    }

    @Test func lightSourcesOnlyWithAsShotTemperature() {
        #expect(WhiteBalancePreset.available(asShotTemperature: nil) == [.asShot, .auto])
        #expect(WhiteBalancePreset.available(asShotTemperature: 5200) == WhiteBalancePreset.allCases)
        #expect(WhiteBalancePreset.allCases.filter { $0.kelvin == nil } == [.asShot, .auto])
    }

    @Test func displayRoundsTo50K() {
        #expect(ParameterMapping.Kelvin.display(5432) == 5450)
        #expect(ParameterMapping.Kelvin.display(5410) == 5400)
    }
}

import Foundation
import Testing

@testable import EditorUI

@Suite struct PhotoInfoTests {
    private let german = Locale(identifier: "de_DE")
    private let english = Locale(identifier: "en_US")

    @Test func fullLine() {
        let line = PhotoInfo.summary(
            camera: "Canon EOS R5", focalLength: 35, fNumber: 2.8, exposureTime: 0.004, iso: 200, locale: english)
        #expect(line == "Canon EOS R5 · 35 mm · ƒ/2.8 · 1/250 s · ISO 200")
    }

    @Test func usesLocaleDecimalSeparator() {
        let line = PhotoInfo.summary(
            camera: nil, focalLength: 4.2, fNumber: 1.8, exposureTime: nil, iso: nil, locale: german)
        #expect(line == "4,2 mm · ƒ/1,8")
    }

    @Test func missingValuesAreLeftOut() {
        #expect(PhotoInfo.summary(camera: nil, focalLength: nil, fNumber: nil, exposureTime: nil, iso: nil).isEmpty)
        #expect(
            PhotoInfo.summary(camera: "iPhone 17 Pro", focalLength: nil, fNumber: nil, exposureTime: nil, iso: 64)
                == "iPhone 17 Pro · ISO 64")
    }

    @Test(arguments: [(0.004, "1/250 s"), (1.0 / 3, "1/3 s"), (0.5, "0.5 s"), (2, "2 s"), (1.5, "1.5 s")])
    func shutterSpeed(seconds: Double, expected: String) {
        #expect(PhotoInfo.exposure(seconds, locale: english) == expected)
    }
}

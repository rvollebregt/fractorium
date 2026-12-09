import Foundation
import Testing
@testable import Fractorium

struct NumberTextTests {
    private func format(_ value: Double) -> String { NumberText.formatted(value, fractionDigits: 0) }

    @Test func presetValueReplacesTheFieldText() {
        #expect(NumberText.refreshed(format(1280), for: 2560, format: format) == format(2560))
    }

    @Test func textTheUserTypedIsKept() {
        #expect(NumberText.refreshed("500", for: 500, format: format) == nil)
    }

    @Test func roundedDisplayIsNotRewritten() {
        let twoDigits: (Double) -> String = { NumberText.formatted($0, fractionDigits: 2) }
        #expect(NumberText.refreshed(twoDigits(1.856), for: 1.856, format: twoDigits) == nil)
    }

    @Test func unparseableTextIsReplaced() {
        #expect(NumberText.refreshed("abc", for: 3, format: format) == format(3))
    }

    @Test func parsingFollowsTheLocale() {
        #expect(NumberText.parsed(NumberText.formatted(2.5, fractionDigits: 1)) == 2.5)
    }
}

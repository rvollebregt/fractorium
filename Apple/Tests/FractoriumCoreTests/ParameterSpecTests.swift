import Foundation
import Testing
@testable import FractoriumCore

struct ParameterSpecTests {
    private var allSpecs: [ParameterSpec] {
        ParameterGroup.flameGroups.flatMap(\.specs)
    }

    @Test func coversEveryFlameParameterOnce() {
        let parameters = allSpecs.map(\.parameter)
        #expect(Set(parameters) == Set(FlameParameter.allCases))
        #expect(parameters.count == FlameParameter.allCases.count)
    }

    @Test func groupTitlesAreUnique() {
        let titles = ParameterGroup.flameGroups.map(\.title)
        #expect(Set(titles).count == titles.count)
    }

    @Test func stepsArePositiveAndFitTheirRange() {
        for spec in allSpecs {
            #expect(spec.step > 0)
            #expect(spec.step < spec.range.upperBound - spec.range.lowerBound)
        }
    }

    @Test func formatsWithConfiguredFractionDigits() {
        let gamma = allSpecs.first { $0.parameter == .gamma }!
        let quality = allSpecs.first { $0.parameter == .quality }!
        #expect(gamma.formatted(1.856).filter(\.isNumber) == "186")
        #expect(quality.formatted(1000).filter(\.isNumber) == "1000")
    }
}

struct ParameterSpecBehaviorTests {
    private let gamma = ParameterGroup.spec(for: .gamma)!

    @Test func findsSpecForEveryParameter() {
        for parameter in FlameParameter.allCases {
            #expect(ParameterGroup.spec(for: parameter)?.parameter == parameter)
        }
    }

    @Test func snapsToStep() {
        #expect(abs(gamma.snapped(1.856) - 1.86) < 1e-9)
        #expect(ParameterGroup.spec(for: .supersample)!.snapped(2.4) == 2)
    }

    @Test func clampsIntoRange() {
        #expect(gamma.clampedToRange(9) == 5)
        #expect(gamma.clampedToRange(0) == 1)
        #expect(gamma.clampedToRange(2) == 2)
    }
}

struct SliderConfigTests {
    @Test func parameterSpecProvidesMatchingSlider() {
        let spec = ParameterGroup.spec(for: .gamma)!
        #expect(spec.slider.label == spec.label)
        #expect(spec.slider.range == spec.range)
    }

    @Test(arguments: XformField.allCases)
    func everyTransformFieldHasAPositiveStep(field: XformField) {
        #expect(field.slider.step > 0)
        #expect(!field.slider.label.isEmpty)
    }

    @Test func colorIndexSliderCoversZeroToOne() {
        #expect(XformField.colorIndex.slider.range == 0...1)
    }
}

struct SliderDefaultTests {
    @Test func flameParametersHaveQtResetValues() {
        #expect(ParameterGroup.spec(for: .brightness)?.slider.defaultValue == 4)
        #expect(ParameterGroup.spec(for: .scale)?.slider.defaultValue == 240)
        #expect(ParameterGroup.spec(for: .deCurve)?.slider.defaultValue == 0.4)
        #expect(ParameterGroup.flameGroups.flatMap(\.specs).allSatisfy { $0.defaultValue != nil })
    }

    @Test func transformFieldsWithoutResetHaveNoDefault() {
        #expect(XformField.weight.slider.defaultValue == nil)
        #expect(XformField.colorIndex.slider.defaultValue == nil)
        #expect(XformField.opacity.slider.defaultValue == 1)
    }

    @Test(arguments: PaletteAdjustmentField.allCases)
    func paletteAdjustmentsResetToNeutral(field: PaletteAdjustmentField) {
        var neutral = PaletteAdjustment()
        neutral[keyPath: field.keyPath] = field.slider.defaultValue!
        #expect(neutral.isNone)
    }
}

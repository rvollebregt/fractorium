import Foundation
import FractoriumCore
import Testing
@testable import Fractorium

struct ExampleLibraryTests {
    @Test func appBundlesTheExampleFlames() {
        let titles = ExampleLibrary.files().map(\.title)
        #expect(titles.count >= 9)
        #expect(titles.contains("B33rheart examples"))
        #expect(titles == titles.sorted { $0.localizedStandardCompare($1) == .orderedAscending })
    }

    @Test func everyBundledExampleLoads() throws {
        try EngineSetup.start()
        for example in ExampleLibrary.files() {
            #expect(try FlameFileIO.load(from: example.url).isEmpty == false, "\(example.title)")
        }
    }
}

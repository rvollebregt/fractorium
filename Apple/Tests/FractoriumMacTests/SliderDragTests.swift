import Testing
@testable import Fractorium

struct SliderDragTests {
    @Test func endReportsStartAndLatestValue() {
        var drag = SliderDrag()
        drag.begin(at: 1.5)
        drag.update(to: 2)
        drag.update(to: 2.75)
        let change = drag.end()
        #expect(change?.from == 1.5)
        #expect(change?.to == 2.75)
    }

    @Test func endWithoutMovementReportsNoChange() {
        var drag = SliderDrag()
        drag.begin(at: 3)
        let change = drag.end()
        #expect(change?.from == 3)
        #expect(change?.to == 3)
    }

    @Test func endWithoutBeginReportsNothing() {
        var drag = SliderDrag()
        #expect(drag.end() == nil)
    }

    @Test func endResetsTheDrag() {
        var drag = SliderDrag()
        drag.begin(at: 1)
        _ = drag.end()
        #expect(!drag.isActive)
        #expect(drag.end() == nil)
    }
}

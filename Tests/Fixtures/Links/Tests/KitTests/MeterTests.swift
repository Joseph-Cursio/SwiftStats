import Kit
import Testing
import XCTest

final class MeterXCTests: XCTestCase {
    private var meter: Meter!

    override func setUp() { meter = Meter(level: 1) }
    func testReads() { XCTAssertEqual(meter.read(), 1) }
    func testNothing() {}
}

struct MeterSuite {
    let meter: Meter

    init() { meter = Meter(gauge: 2) }

    @Test func reads() { #expect(meter.read() == 2) }
    @Test func nothing() {}
}

struct OtherMeterSuite {
    @Test func nothing() {}
}

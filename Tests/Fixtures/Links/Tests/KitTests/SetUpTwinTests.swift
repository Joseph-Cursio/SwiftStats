import Kit
import Testing
import XCTest

@Suite private struct Shared {
    init() { _ = coolDown() }

    @Test func third() {}
    @Test func fourth() {}
}

final class ArrangedTests: XCTestCase {
    override func setUpWithError() throws { _ = arrange() }
    func testNothing() {}
}

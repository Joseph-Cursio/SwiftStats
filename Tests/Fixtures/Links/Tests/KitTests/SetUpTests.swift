import Kit
import Testing

@Suite private struct Shared {
    init() { _ = warmUp() }

    @Test func first() {}
    @Test static func second() {}
}

@Suite struct Converted {
    func setUp() -> Int { prepare() }

    @Test func calls() { #expect(setUp() == 1) }
    @Test func nothing() {}
}

@Suite struct Defaulted {
    init(times: Int = 1) { _ = unfold() }

    @Test func opens() {}
}

@Suite struct Plain {
    init() {}
    init(times: Int = 1) { _ = stow() }

    @Test func closes() {}
}

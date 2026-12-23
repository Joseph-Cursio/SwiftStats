@testable import Risky
import Testing

@Test func crashes() {
    #expect(Crash.unwrapped(1) == 1)
    #expect(Crash.fallback(2, nil) == 2)
    #expect(Crash.branch(nil, false) == 0)
    #expect(Crash.ranSignature(nil) == 1)
    #expect(Crash.inactive(nil) == 2)
    #expect(Crash.outer(nil) == 3)
    #expect(Crash.pair(1, 2) == 3)
    #expect(Crash.mixed(4, false) == 4)
    #expect(Crash.cast(5) == 5)
}

@Test func races() {
    let worked = Worked()
    worked.work()
    #expect(worked.count == 1)
    #expect(OnlyBuilt().count == 0)
    Tally.bump()
    #expect(Settings().parsed == 5)
    let boxed = Boxed()
    boxed.value = 3
    #expect(boxed.value == 3)
    #expect(Released().count == 0)
}

@Test func parts() {
    #expect(Parts.firstElement(nil) == 0)
    #expect(Parts.either(1, nil, true) == 1)
    #expect(Parts.fallback(1, nil) == 1)
    #expect(Parts.cast(nil) == 0)
    #expect(Parts.parsed(nil, 3) == 3)
    #expect(Parts.laterCondition(nil, nil) == 0)
    #expect(Parts.total([]) == 0)
}

@Test func uses() {
    #expect(ReadCache().table.count == 1)
    _ = UnreadCache()
    #expect(Holder(4).value == 4)
    #expect(GeneratedBox().value == 0)
}

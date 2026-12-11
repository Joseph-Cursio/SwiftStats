import CouplingCore
import Testing

/// A test helper naming the other.
struct HelperA {
    /// Its partners.
    var partners: [HelperB] = []
}

/// The other test helper.
struct HelperB {
    /// Its partners.
    var partners: [HelperA] = []
}

/// The Coupling fixture's tests.
struct CouplingCoreTests {
    /// A new ledger is empty.
    @Test func ledgerStartsEmpty() {
        #expect(makeLedger().total == 0)
        #expect(HelperA().partners.isEmpty && HelperB().partners.isEmpty)
    }
}

/// The ledger most cases name.
public struct Ledger {
    /// The running total.
    public var total: Int

    /// A ledger holding `total`.
    public init(total: Int) {
        self.total = total
    }
}

/// A ledger, made by a free function: an ownerless referrer of `Ledger`.
public func makeLedger() -> Ledger {
    Ledger(total: 0)
}

/// A shop with a nested item type.
public struct Shop {
    /// An item of the shop.
    public struct Item {
        /// An item.
        public init() {}
    }

    /// A shop.
    public init() {}

    /// Opens the shop.
    public func open() -> Int {
        1
    }
}

/// A shop, made by a free function, so callers can use one without naming
/// the type.
public func makeShop() -> Shop {
    Shop()
}

#if COUPLING_FLAG
/// A type under a condition no build defines.
struct Flagged {
    /// Its ledger.
    let ledger: Ledger
}
#endif

#if COUPLING_NEVER
/// An extension of a nested type `Ledger` doesn't have.
extension Ledger.Missing {}
#endif

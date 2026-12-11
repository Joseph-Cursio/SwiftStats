import CouplingCore

/// An extension of `Ledger` from this module naming `Shop`, which `Ledger`
/// names nowhere in its own module.
extension Ledger {
    /// A shop to stock.
    public func stock() -> CouplingCore.Shop {
        CouplingCore.Shop()
    }
}

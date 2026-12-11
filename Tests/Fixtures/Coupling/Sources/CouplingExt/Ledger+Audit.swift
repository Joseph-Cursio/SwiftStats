import CouplingCore

/// An extension of `Ledger` from this module, naming `Auditor`: with
/// `Auditor`'s ledger, an index cycle across the two modules.
extension Ledger {
    /// An auditor of the ledger.
    public func audit() -> Auditor {
        Auditor(ledger: self)
    }
}

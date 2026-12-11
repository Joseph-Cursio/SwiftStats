/// Local types: two `Collector`s in two functions, and two `Probe`s in
/// sibling scopes of one function.
struct Locals {
    /// The first function with a local `Collector`.
    func first() -> Int {
        struct Collector {
            let ledger: Ledger
        }
        return Collector(ledger: makeLedger()).ledger.total
    }

    /// The second function with a local `Collector`.
    func second() -> Int {
        struct Collector {
            var ledgers: [Ledger] = []
        }
        return Collector().ledgers.count
    }

    /// A local `Probe` in each branch.
    func probe(_ flag: Bool) -> Int {
        if flag {
            struct Probe {
                let size = 1
            }
            return Probe().size
        } else {
            struct Probe {
                let size = 2
            }
            return Probe().size
        }
    }
}

import CouplingCore

// A system module under a condition that is false on macOS.
#if canImport(Glibc)
import Glibc
#endif

// Top-level code: a ledger made and printed.
let ledger = makeLedger()
print(ledger.total)

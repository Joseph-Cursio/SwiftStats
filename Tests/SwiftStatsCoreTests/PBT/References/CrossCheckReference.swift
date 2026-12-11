//
//  CrossCheckReference.swift
//  SwiftStatsCoreTests
//
//  The cross-check's reference implementation, for
//  `CrossCheckPBT.classificationMatchesReference` (M7b design §9.4). The
//  checker's agent wrote it in step 7, before the product code, from design
//  §6.2–§6.3.1's words only (with §9.1's errata), and never read
//  SwiftStats' cross-check. Given the stored facts of both sides, it lists
//  every item each family gives and classes each one: a table of
//  predicates in the kind list's order, then the three derivations for
//  referrers, module values and cycles. Its readings are the checker's
//  (`Scripts/coupling-check.py crosscheck`, step notes
//  `m7b-07-checker.md`, readings 71 onwards), so neither can drift from
//  the other unnoticed. When the product disagrees with either, the design
//  settles it.
//
//  It knows nothing of JSON fields, counts or order. Items come back as
//  (family, side, kind, key), sorted, and the property compares them as a
//  set with the product's items, spelled the same way (`Item.key`).
//

/// The cross-check, re-derived from design §6.2–§6.3.1.
enum CrossCheckReference {
    /// Every item `facts` give, each with its kind, in (family, kind, side,
    /// key) order. Keys are compared by code points.
    static func items(of facts: Facts) -> [Item] {
        CrossCheckReferenceRun(facts: facts).items()
    }
}

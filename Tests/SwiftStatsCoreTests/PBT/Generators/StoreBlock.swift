//
//  StoreBlock.swift
//  SwiftStatsCoreTests
//
//  The parts of a scan the store keeps as rows of their own beside the
//  report blob (PRD §9): each collector's block (coverage, mutation
//  results, the T1 build, index and dead code), the history with its
//  change-coupling pairs, and the M4 facts (property candidates, clone
//  classes and law checks). A store round-trip case saves each or leaves
//  it out.
//

/// A part of a scan the store keeps as rows.
enum StoreBlock: String, CaseIterable, Sendable, Comparable {
    /// The M7 T1 build's timings.
    case build
    /// The M5 coverage.
    case coverage
    /// The M7 dead code.
    case deadCode
    /// The history, with its change-coupling pairs.
    case history
    /// The M7 index results.
    case index
    /// The M6 mutation results.
    case mutation
    /// The M4 facts: property candidates, clone classes and law checks.
    case rowFacts

    /// Whether `lhs` comes before `rhs` in declaration order.
    static func < (lhs: Self, rhs: Self) -> Bool {
        allCases.firstIndex(of: lhs) ?? 0 < allCases.firstIndex(of: rhs) ?? 0
    }

    /// The blocks whose bits are set in `mask`, the first case its lowest
    /// bit.
    static func blocks(in mask: Int) -> Set<Self> {
        Set(allCases.enumerated().filter { mask >> $0.offset & 1 == 1 }.map(\.element))
    }
}

//
//  SyntaxCouplingReport.swift
//  SwiftStatsCore
//
//  The syntax side's coupling beyond each record's (M7b, design §2.3–§2.5,
//  §7.4), the scan JSON's `syntaxCoupling`: every syntax type with its
//  values, in identity order; the edges between them, by their endpoints'
//  places in that order; the syntax cycles, numbered largest first, then
//  by first member, members in identity order; each target's import pairs
//  and its unresolved extensions; and the cross-check against the index.
//  It is present exactly when `metrics.couplingDefinition` is set, even
//  with every list empty; the module values are in the module-scope
//  roll-ups. The cross-check is recomputed from the report's stored facts
//  whenever the scan attaches its index results (`ScanReport.with(index:
//  status:)`); until then it reads "needs index: absent".
//

/// The syntax side's types, edges, cycles, imports and the cross-check.
public struct SyntaxCouplingReport: Codable, Hashable, Sendable {
    /// One syntax cycle.
    public struct TypeCycle: Codable, Hashable, Sendable {
        /// Its number, from 1: largest first, then by first member.
        public let number: Int
        /// Its members, in identity order.
        public let members: [SyntaxTypeIdentity]
    }

    /// Every syntax type, in identity order.
    public let types: [SyntaxTypeValues]
    /// Every stored edge, by its source's place in `types`, then its
    /// target's.
    public let typeEdges: [SyntaxTypeEdge]
    /// The syntax cycles, by number.
    public let typeCycles: [TypeCycle]
    /// Each target's import pairs, by importing target, then imported
    /// module, in NFC order with code point order breaking ties.
    public let moduleEdges: [SyntaxModuleEdge]
    /// The unresolved extensions, by target, file, line and extended type,
    /// in NFC order with code point order breaking ties.
    public let unresolvedExtensions: [SyntaxUnresolvedExtension]
    /// The cross-check against the index side.
    public let crossCheck: CrossCheckReport

    /// The block with `crossCheck` replacing its cross-check.
    func with(crossCheck: CrossCheckReport) -> Self {
        Self(
            types: types,
            typeEdges: typeEdges,
            typeCycles: typeCycles,
            moduleEdges: moduleEdges,
            unresolvedExtensions: unresolvedExtensions,
            crossCheck: crossCheck
        )
    }
}

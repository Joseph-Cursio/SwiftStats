//
//  StoredSyntaxCoupling.swift
//  SwiftStatsCore
//
//  A snapshot's syntax-side coupling read back from the store's v7 rows
//  (M7b, design §7.2): every syntax type with its values, in identity
//  order; the edges between them, their endpoints by identity, by their
//  endpoints' places in that order; the import pairs; and the unresolved
//  extensions. The cycles aren't stored as a list: each type holds its
//  cycle's number, and the list is rebuilt from those. A snapshot holds it
//  exactly when its report has a coupling definition, even with every list
//  empty (design §4); the module values are in its roll-up rows, and the
//  cross-check only in its report.
//

/// A snapshot's syntax types, edges, import pairs and unresolved
/// extensions.
public struct StoredSyntaxCoupling: Hashable, Sendable {
    /// Every syntax type, in identity order.
    public let types: [SyntaxTypeValues]
    /// Every edge, by its source's place in `types`, then its target's.
    public let edges: [SyntaxTypeEdge]
    /// The import pairs, by importing target, then imported module, in NFC
    /// order with code point order breaking ties.
    public let moduleEdges: [SyntaxModuleEdge]
    /// The unresolved extensions, by target, file, line and extended type.
    public let unresolvedExtensions: [SyntaxUnresolvedExtension]

    /// The syntax cycles the types' numbers make: each number's types, in
    /// identity order, by number.
    public var cycles: [SyntaxCouplingReport.TypeCycle] {
        let members = Dictionary(grouping: types.filter { $0.cycle != nil }) { $0.cycle ?? 0 }
        return members.keys.sorted().map { number in
            SyntaxCouplingReport.TypeCycle(number: number, members: (members[number] ?? []).map(\.identity))
        }
    }

    /// Creates the stored block. Fields are documented on their properties.
    public init(
        types: [SyntaxTypeValues],
        edges: [SyntaxTypeEdge],
        moduleEdges: [SyntaxModuleEdge],
        unresolvedExtensions: [SyntaxUnresolvedExtension]
    ) {
        self.types = types
        self.edges = edges
        self.moduleEdges = moduleEdges
        self.unresolvedExtensions = unresolvedExtensions
    }

    /// The scan JSON's `syntaxCoupling` these rows hold, with `crossCheck`,
    /// which has no rows.
    func report(crossCheck: CrossCheckReport) -> SyntaxCouplingReport {
        SyntaxCouplingReport(
            types: types,
            typeEdges: edges,
            typeCycles: cycles,
            moduleEdges: moduleEdges,
            unresolvedExtensions: unresolvedExtensions,
            crossCheck: crossCheck
        )
    }
}

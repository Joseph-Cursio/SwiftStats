//
//  SyntaxCouplingBuilderPBT+Defects.swift
//  SwiftStatsCoreTests
//
//  Meta-tests feeding planted defects' blocks to the check of
//  `SyntaxCouplingBuilderPBT` (D15): of two entries for one edge the last
//  stored; the second of two types on one identity giving the first its
//  edges; an edge that no reference counts for marked `aliasOnly`; and a
//  cycle with no stored member kept. Each block is the builder's own for a
//  draw made by hand (`+Examples`), changed as the defect would. The last
//  can't be had from a builder with the defect: with two such cycles its
//  numbering reads a first member that isn't there, and traps.
//

@testable import SwiftStatsCore
import Testing

extension SyntaxCouplingBuilderPBT {
    /// Expects the check to find `edges` and `cycles` wrong in the block of
    /// `draw`, in place of its own, each made from its own by `change`.
    private static func expectDetected(
        _ defect: String,
        in draw: BuilderJoinModel.Draw,
        sourceLocation: SourceLocation,
        change: (SyntaxCouplingReport) throws -> SyntaxCouplingReport
    ) throws {
        let built = try built(draw)
        let changed = SyntaxCouplingPBT.replacing(built, report: try change(built.report))
        #expect(changed.report != built.report, sourceLocation: sourceLocation)
        #expect(check(built, against: model(draw)), sourceLocation: sourceLocation)
        PlantedDefect.expectDetected(defect, sourceLocation: sourceLocation) {
            check(changed, against: model(draw))
        }
    }

    /// `edge` with what the arguments say in place of its own.
    private static func edge(
        _ edge: SyntaxTypeEdge,
        target: SyntaxTypeIdentity,
        kinds: [SyntaxTypeEdge.Kind],
        aliasOnly: Bool
    ) -> SyntaxTypeEdge {
        SyntaxTypeEdge(
            source: edge.source,
            target: target,
            kinds: kinds,
            targetClass: edge.targetClass,
            weakOrUnowned: edge.weakOrUnowned,
            references: edge.references,
            aliasOnly: aliasOnly,
            conditionalReferences: edge.conditionalReferences,
            file: edge.file,
            line: edge.line
        )
    }

    @Test("the check detects the last of an edge's entries stored")
    func lastEntryDetected() throws {
        try Self.expectDetected(
            "the last of an edge's two entries is stored",
            in: Self.synthetic,
            sourceLocation: #_sourceLocation
        ) { report in
            let edges = report.typeEdges.map { edge in
                Self.edge(edge, target: edge.target, kinds: [.signature, .wrapper], aliasOnly: edge.aliasOnly)
            }
            return SyntaxCouplingPBT.replacing(report, typeEdges: edges)
        }
    }

    @Test("the check detects the second type's edges given to the first of one identity")
    func mergedEdgesDetected() throws {
        try Self.expectDetected(
            "the second type's edge is stored as the first's",
            in: Self.sharedIdentity,
            sourceLocation: #_sourceLocation
        ) { report in
            let target = try #require(report.types.first { $0.typePath == "Bb" }).identity
            let merged = report.typeEdges.map { edge in
                Self.edge(edge, target: target, kinds: edge.kinds, aliasOnly: edge.aliasOnly)
            }
            return SyntaxCouplingPBT.replacing(report, typeEdges: report.typeEdges + merged)
        }
    }

    @Test("the check detects an edge with no reference marked aliasOnly")
    func emptyAliasDetected() throws {
        try Self.expectDetected(
            "an edge that no reference counts for is by typealias only",
            in: Self.synthetic,
            sourceLocation: #_sourceLocation
        ) { report in
            let edges = report.typeEdges.map { edge in
                Self.edge(edge, target: edge.target, kinds: edge.kinds, aliasOnly: true)
            }
            return SyntaxCouplingPBT.replacing(report, typeEdges: edges)
        }
    }

    @Test("the check detects a cycle kept with no stored member")
    func emptyCycleDetected() throws {
        try Self.expectDetected(
            "a cycle with no stored member is kept",
            in: Self.emptyCycle,
            sourceLocation: #_sourceLocation
        ) { report in
            let empty = SyntaxCouplingReport.TypeCycle(number: report.typeCycles.count + 1, members: [])
            return SyntaxCouplingPBT.replacing(report, typeCycles: report.typeCycles + [empty])
        }
    }
}

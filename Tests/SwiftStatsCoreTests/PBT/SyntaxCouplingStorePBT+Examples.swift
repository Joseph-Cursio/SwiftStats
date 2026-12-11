//
//  SyntaxCouplingStorePBT+Examples.swift
//  SwiftStatsCoreTests
//
//  The store round trip's named examples (M7b, design §9.4), each calling
//  its check: a draft with no slot held and no index rows; the first seeded draft
//  with a cycle and a group, with rows of every mask bit and both
//  referrer kinds; and a meta-test feeding planted defects' reads to the
//  check: the edges read back reversed, a mask bit lost, a cycle lost.
//

import Foundation
@testable import SwiftStatsCore
import Testing

extension SyntaxCouplingStorePBT {
    /// The place in `IndexEdgeListGen.endpoints` of the other module's
    /// type, the file-scoped type and the first type.
    static let (otherModuleType, fileScopedType, firstType) = (3, 4, 0)
    /// The place in `IndexEdgeListGen.containers` of the file container.
    static let fileContainer = 3
    /// The everyBit owner row's first reference's line and column.
    static let (firstLine, firstColumn) = (3, 9)

    /// Rows of every defined mask bit, owner and container referrers, one
    /// unplaced, by ordinal (the rows keep the ordinals given).
    static let everyBit = IndexEdgeLists(
        typeEdges: [
            IndexTypeEdge(
                ordinal: 0,
                target: IndexEdgeListGen.endpoints[otherModuleType],
                source: nil,
                fromContainer: IndexEdgeListGen.containers[fileContainer],
                mask: TypeEdgeMask.named.map(\.name),
                file: nil,
                line: nil,
                column: nil
            ),
            IndexTypeEdge(
                ordinal: 1,
                target: IndexEdgeListGen.endpoints[firstType],
                source: IndexEdgeListGen.endpoints[fileScopedType],
                fromContainer: nil,
                mask: ["edge", "sameTarget", "ownerTarget", "typeMention", "siteQualifier"],
                file: "Sources/Lib/Main.swift",
                line: firstLine,
                column: firstColumn
            )
        ],
        systemModules: [
            IndexSystemModule(module: "Other", systemModule: "Swift"),
            IndexSystemModule(module: "Lib", systemModule: "Darwin")
        ]
    )

    /// The first seeded draft with no slot held (its local types and
    /// groups kept).
    static func emptyDraft() throws -> SyntaxModuleDraft {
        var random = SyntaxModuleGenTests.seeded
        let draft = try SyntaxModuleGen.drafted.run(using: &random, limit: SyntaxModuleGenTests.attempts)
        return draft.with(slots: draft.slots.map { slot in
            SyntaxModuleDraft.Slot(
                present: false,
                kind: slot.kind,
                file: slot.file,
                parent: slot.parent,
                inExtension: slot.inExtension,
                fileScoped: slot.fileScoped
            )
        })
    }

    @Test("a draft with no slot held and no index rows read back as saved")
    func emptyExample() throws {
        let made = try TemporaryStore("SyntaxCouplingStorePBT")
        defer { made.remove() }
        let empty = IndexEdgeLists(typeEdges: [], systemModules: [])
        let index = try Self.indexSnapshot()
        let trip = try Self.roundTrip(try Self.emptyDraft(), lists: empty, index: index, in: made.store)

        #expect(Self.checkRoundTrip(trip))
        #expect(trip.storedLists == empty)
        #expect(trip.block.types.allSatisfy { $0.kindClass == .group || $0.localTo.isEmpty == false })
    }

    @Test("the first seeded draft with a cycle and a group, and rows of every mask bit, read back as saved")
    func everyBitExample() throws {
        let made = try TemporaryStore("SyntaxCouplingStorePBT")
        defer { made.remove() }
        let draft = try SyntaxCouplingPBT.seededDraft(
            holding: [SyntaxModuleDraft.twoCycle, SyntaxModuleDraft.groupType]
        )
        let trip = try Self.roundTrip(draft, lists: Self.everyBit, index: try Self.indexSnapshot(), in: made.store)

        #expect(Self.checkRoundTrip(trip))
        #expect(trip.block.typeCycles.isEmpty == false)
        #expect(trip.storedLists?.typeEdges.map(\.target.typePath) == ["Gamma", "Alpha"])
        #expect(trip.storedLists?.typeEdges.first?.mask == TypeEdgeMask.named.map(\.name))
    }

    @Test("a planted defect's reads fail rowsRoundTrip's law")
    func defectsDetected() throws {
        let made = try TemporaryStore("SyntaxCouplingStorePBT")
        defer { made.remove() }
        let draft = try SyntaxCouplingPBT.seededDraft(holding: [SyntaxModuleDraft.twoCycle])
        let trip = try Self.roundTrip(draft, lists: Self.everyBit, index: try Self.indexSnapshot(), in: made.store)
        let lists = try #require(trip.storedLists)
        let block = try #require(trip.storedBlock)
        let edited = { (storedBlock: SyntaxCouplingReport?, storedLists: IndexEdgeLists?) in
            RoundTrip(block: trip.block, storedBlock: storedBlock, lists: trip.lists, storedLists: storedLists)
        }
        let lostBit = lists.typeEdges.map { edge in
            IndexTypeEdge(
                ordinal: edge.ordinal,
                target: edge.target,
                source: edge.source,
                fromContainer: edge.fromContainer,
                mask: edge.mask.filter { $0 != "nested" },
                file: edge.file,
                line: edge.line,
                column: edge.column
            )
        }

        let reversedEdges = IndexEdgeLists(typeEdges: lists.typeEdges.reversed(), systemModules: lists.systemModules)
        let lostCycle = SyntaxCouplingPBT.replacing(block, typeCycles: Array(block.typeCycles.dropLast()))

        #expect(Self.checkRoundTrip(trip))
        PlantedDefect.expectDetected("the edges read back reversed", sourceLocation: #_sourceLocation) {
            Self.checkRoundTrip(edited(block, reversedEdges))
        }
        PlantedDefect.expectDetected("a mask bit lost", sourceLocation: #_sourceLocation) {
            Self.checkRoundTrip(edited(block, IndexEdgeLists(typeEdges: lostBit, systemModules: lists.systemModules)))
        }
        PlantedDefect.expectDetected("a cycle lost", sourceLocation: #_sourceLocation) {
            Self.checkRoundTrip(edited(lostCycle, lists))
        }
    }
}

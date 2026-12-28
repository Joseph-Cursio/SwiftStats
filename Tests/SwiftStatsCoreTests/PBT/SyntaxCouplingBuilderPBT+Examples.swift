//
//  SyntaxCouplingBuilderPBT+Examples.swift
//  SwiftStatsCoreTests
//
//  Four draws made by hand for the check of `SyntaxCouplingBuilderPBT`
//  (M7b, design §2.4 and erratum E15), on the package the generator edits:
//  a declaration's reference that a range of each file holds, a cycle with
//  no stored member, two types on one identity, and the two synthetic
//  shapes together. Each also states what is stored, so that the model
//  isn't the only word on it.
//

import SwiftCodeMetrics
@testable import SwiftStatsCore
import Testing

extension SyntaxCouplingBuilderPBT {
    /// The first file.
    static let one = SyntaxAnalysisGen.path(SyntaxAnalysisGen.oneName)
    /// The second.
    static let two = SyntaxAnalysisGen.path(SyntaxAnalysisGen.twoName)

    /// A declaration's reference in an `#if` of One.swift, whose offset a
    /// range of `Aa` in Two.swift holds outside any.
    static var heldTwice: BuilderJoinModel.Draw {
        get throws {
            let post = try #require(SyntaxAnalysisGen.halfConditionalPosts.first { post in
                let slot = SyntaxAnalysisGen.base.slots[post.slot]
                return post.path == "Aa" && slot.file == one && slot.isConditional
            })
            return draw(
                without: [],
                split: [],
                edges: [edge("Aa", "Dd")],
                references: [reference(type("Aa"), at: post.slot, to: type("Dd"))]
            )
        }
    }

    /// Two cycles, both records of the first's members left out.
    static var emptyCycle: BuilderJoinModel.Draw {
        draw(
            without: ["Cc", "Dd"],
            split: [],
            edges: [edge("Cc", "Dd"), edge("Dd", "Cc"), edge("Bb", "Aa"), edge("Aa", "Bb")],
            references: []
        )
    }

    /// Two `Book`s, Two.swift's first, each with an edge to `Aa` or `Bb`
    /// and a function's reference to `Aa` in its record.
    static var sharedIdentity: BuilderJoinModel.Draw {
        draw(
            without: [],
            split: [two, one],
            edges: [
                BuilderJoinModelTests.edge(BuilderJoinModelTests.half(two), type("Aa")),
                BuilderJoinModelTests.edge(BuilderJoinModelTests.half(one), type("Bb"))
            ],
            references: [
                reference(nil, at: slot(in: SyntaxAnalysisGen.splitPath, file: one), to: type("Aa")),
                reference(nil, at: slot(in: SyntaxAnalysisGen.splitPath, file: two), to: type("Aa"))
            ]
        )
    }

    /// Two entries for one edge, and a reference of another bucket beside
    /// it.
    static var synthetic: BuilderJoinModel.Draw {
        let second = BuilderJoinModel.DrawnEdge(
            source: type("Cc"),
            target: type("Dd"),
            kinds: [.wrapper, .signature],
            targetClass: .view,
            isWeakOrUnowned: true
        )
        return draw(
            without: [],
            split: [],
            edges: [edge("Cc", "Dd"), second],
            references: [
                BuilderJoinModel.Reference(
                    holder: type("Cc"),
                    slot: slot(in: "Cc", file: one),
                    target: type("Dd"),
                    bucket: .platform,
                    spelling: "Dd"
                )
            ]
        )
    }

    /// The module's type at `path`.
    static func type(_ path: String) -> BuilderJoinModel.ModuleType {
        BuilderJoinModelTests.type(path)
    }

    /// A plain edge between the types at `source` and `target`.
    static func edge(_ source: String, _ target: String) -> BuilderJoinModel.DrawnEdge {
        BuilderJoinModelTests.edge(type(source), type(target))
    }

    /// A plain reference of the module's bucket.
    static func reference(
        _ holder: BuilderJoinModel.ModuleType?,
        at slot: Int,
        to target: BuilderJoinModel.ModuleType
    ) -> BuilderJoinModel.Reference {
        BuilderJoinModel.Reference(
            holder: holder,
            slot: slot,
            target: target,
            bucket: .module,
            spelling: target.path
        )
    }

    /// The first slot of the package in `file` whose innermost record is of
    /// the type at `path`; the free function's when there is none.
    static func slot(in path: String, file: String) -> Int {
        let base = SyntaxAnalysisGen.base
        return base.slots.firstIndex { slot in
            slot.file == file && slot.enclosing.first.map { base.records[$0].type } == path
        } ?? 0
    }

    /// A draw without the records of the types at `omitted`.
    static func draw(
        without omitted: [String],
        split: [String],
        edges: [BuilderJoinModel.DrawnEdge],
        references: [BuilderJoinModel.Reference]
    ) -> BuilderJoinModel.Draw {
        let records = SyntaxAnalysisGen.base.records
        return BuilderJoinModel.Draw(
            omitted: Set(records.indices.filter { omitted.contains(records[$0].type) }),
            splitFiles: split,
            edges: edges,
            references: references
        )
    }

    /// The model of the package after `draw`.
    static func model(_ draw: BuilderJoinModel.Draw) -> BuilderJoinModel {
        BuilderJoinModel(base: SyntaxAnalysisGen.base, draw: draw)
    }

    /// What the builder makes of the package after `draw`.
    static func built(_ draw: BuilderJoinModel.Draw) throws -> SyntaxCouplingBuilder.Built {
        try SyntaxAnalysisGen.applied(draw, to: SyntaxAnalysisGen.harness()).built()
    }

    @Test("a declaration's reference that both files hold, in an #if of one, has no place and isn't conditional")
    func heldByTwoFiles() throws {
        let draw = try Self.heldTwice
        let built = try Self.built(draw)
        #expect(Self.check(built, against: Self.model(draw)))
        #expect(Self.edges(built.report).map(BuilderJoinModelTests.credited) == ["1 0 -"])
    }

    @Test("a cycle with no stored member isn't kept, and the next one is the first")
    func cycleWithNoMember() throws {
        let built = try Self.built(Self.emptyCycle)
        #expect(Self.check(built, against: Self.model(Self.emptyCycle)))
        #expect(built.report.typeCycles.map(\.number) == [1])
        #expect(built.report.typeCycles.map { $0.members.map(\.typePath) } == [["Aa", "Bb"]])
        #expect(built.report.typeEdges.count == 2)
    }

    @Test("the second of two types on one identity gives the first neither its edges nor its references")
    func twoOnOneIdentity() throws {
        let built = try Self.built(Self.sharedIdentity)
        #expect(Self.check(built, against: Self.model(Self.sharedIdentity)))
        #expect(built.report.typeEdges.map(\.target.typePath) == ["Aa"])
        #expect(built.report.typeEdges.map(\.references) == [1])
        #expect(built.report.typeEdges.map(\.file) == [Self.two])
    }

    @Test("of two entries for one edge the first is stored, and a reference of another bucket counts for neither")
    func twoEntries() throws {
        let built = try Self.built(Self.synthetic)
        #expect(Self.check(built, against: Self.model(Self.synthetic)))
        #expect(built.report.typeEdges.map { $0.kinds.map(\.rawValue) } == [["body"]])
        #expect(built.report.typeEdges.map(\.weakOrUnowned) == [false])
        #expect(Self.edges(built.report).map(BuilderJoinModelTests.credited) == ["0 0 -"])
        #expect(built.warnings.isEmpty)
    }
}

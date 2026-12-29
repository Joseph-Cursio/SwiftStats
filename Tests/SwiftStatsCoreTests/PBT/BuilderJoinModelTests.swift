//
//  BuilderJoinModelTests.swift
//  SwiftStatsCoreTests
//
//  `BuilderJoinModel` on cases worked by hand from the M7b design's words
//  (§2.4, §3.2, §3.3, §3.6, §3.7, erratum E15) and the readings settled for
//  them, never from the builder; their author had not read the files under
//  `Sources/SwiftStatsCore/Coupling` or their tests. `Sample` has the base
//  and how its lines are counted. `+References` has the declarations'
//  references, `+Cycles` the cycles, and `+Warnings` the warnings.
//

import SwiftCodeMetrics
@testable import SwiftStatsCore
import Testing

/// The builder's reference model, by hand.
@Suite("BuilderJoinModel")
struct BuilderJoinModelTests {
    /// The base's types, in identity order.
    static let paths = ["Aa", "Bb", "Bb.Inner", "Book", "Cc", "Dd", "String"]

    /// The module's type at `path`, keyed by no file.
    static func type(_ path: String) -> BuilderJoinModel.ModuleType {
        BuilderJoinModel.ModuleType(path: path, file: nil)
    }

    /// The half of `Book` in `file`.
    static func half(_ file: String) -> BuilderJoinModel.ModuleType {
        BuilderJoinModel.ModuleType(path: "Book", file: file)
    }

    /// The identity of the type at `path`.
    static func identity(_ path: String) -> SyntaxTypeIdentity {
        SyntaxTypeIdentity(
            module: "Lib",
            typePath: path,
            typeFile: "",
            kindClass: path == "String" ? .group : .nominal,
            localTo: ""
        )
    }

    /// A plain edge.
    static func edge(
        _ source: BuilderJoinModel.ModuleType,
        _ target: BuilderJoinModel.ModuleType
    ) -> BuilderJoinModel.DrawnEdge {
        BuilderJoinModel.DrawnEdge(
            source: source,
            target: target,
            kinds: [.body],
            targetClass: nil,
            isWeakOrUnowned: false
        )
    }

    /// A reference at `place` to `target`, a type of the module, spelled
    /// `spelling` and held by `holder`'s declarations or, for nil, by a
    /// function.
    static func reference(
        _ holder: BuilderJoinModel.ModuleType?,
        _ place: SamplePlace,
        _ target: BuilderJoinModel.ModuleType,
        _ spelling: String
    ) -> BuilderJoinModel.Reference {
        reference(holder, place, target, spelling, bucket: .module)
    }

    /// The same with any target and bucket.
    static func reference(
        _ holder: BuilderJoinModel.ModuleType?,
        _ place: SamplePlace,
        _ target: BuilderJoinModel.ModuleType?,
        _ spelling: String,
        bucket: TypeBucket?
    ) -> BuilderJoinModel.Reference {
        BuilderJoinModel.Reference(
            holder: holder,
            slot: place.rawValue,
            target: target,
            bucket: bucket,
            spelling: spelling
        )
    }

    /// The model of the base with `omitted` left out and `Book` split into
    /// the halves of the files in `split`, in SwiftCodeMetrics' order.
    static func model(
        omitted: Set<SampleRecord>,
        split: [String],
        edges: [BuilderJoinModel.DrawnEdge],
        references: [BuilderJoinModel.Reference]
    ) -> BuilderJoinModel {
        BuilderJoinModel(
            base: Sample.base,
            draw: BuilderJoinModel.Draw(
                omitted: Set(omitted.map(\.rawValue)),
                splitFiles: split,
                edges: edges,
                references: references
            )
        )
    }

    /// What an edge's references come to, `aliasOnly` aside:
    /// `<references> <conditional> <file>:<line>`, or `-` for no place.
    static func credited(_ edge: BuilderJoinModel.StoredEdge) -> String {
        let place = edge.file.map { "\($0):\(edge.line ?? 0)" } ?? "-"
        return "\(edge.references) \(edge.conditionalReferences) \(place)"
    }

    @Test("The sample lists every record and slot in its enum's order")
    func sampleIsWhole() {
        #expect(Sample.base.records.count == SampleRecord.allCases.count)
        #expect(Sample.base.slots.map(\.name) == SamplePlace.allCases.map { "\($0)" })
        for slot in Sample.base.slots {
            #expect(slot.enclosing.allSatisfy { index in
                let record = Sample.base.records[index]
                return record.file == slot.file && record.range.contains(slot.offset)
            })
        }
    }

    @Test("With no edit there are seven types in identity order, and no warning")
    func plainBase() {
        let model = Self.model(omitted: [], split: [], edges: [], references: [])
        #expect(model.types.map(\.identity) == Self.paths.map(Self.identity))
        #expect(model.types.map { "\($0.file):\($0.line)" } == [
            "\(Sample.one):3", "\(Sample.one):7", "\(Sample.one):8", "\(Sample.one):15", "\(Sample.one):11",
            "\(Sample.two):25", "\(Sample.one):13"
        ])
        #expect(model.types.allSatisfy { $0.cycle == nil })
        #expect(model.edges.isEmpty)
        #expect(model.cycles.isEmpty)
        #expect(model.warnings.isEmpty)
    }

    @Test("A plain edge with a function's reference in each file takes the first file's place")
    func plainEdge() {
        // Listed with Two.swift's first. The kinds come unsorted, one twice.
        let drawn = BuilderJoinModel.DrawnEdge(
            source: Self.type("Aa"),
            target: Self.type("Dd"),
            kinds: [.signature, .body, .signature, .casePayload],
            targetClass: .concrete,
            isWeakOrUnowned: true
        )
        let model = Self.model(
            omitted: [],
            split: [],
            edges: [drawn],
            references: [
                Self.reference(nil, .aaExtension, Self.type("Dd"), "Dd"),
                Self.reference(nil, .aaOneIf, Self.type("Dd"), "Alias")
            ]
        )
        #expect(model.edges.count == 1)
        let edge = model.edges.first
        #expect(edge?.source == Self.identity("Aa"))
        #expect(edge?.target == Self.identity("Dd"))
        #expect(edge?.kinds == ["body", "case_payload", "signature"])
        #expect(edge?.targetClass == "concrete")
        #expect(edge?.weakOrUnowned == true)
        #expect(edge?.aliasOnly == false)
        #expect(model.edges.map(Self.credited) == ["2 1 \(Sample.one):5"])
        #expect(model.warnings.isEmpty)
    }

    @Test("An edge no reference counts for has no place and isn't alias only")
    func bareEdge() {
        let model = Self.model(
            omitted: [],
            split: [],
            edges: [Self.edge(Self.type("Aa"), Self.type("Dd"))],
            references: []
        )
        #expect(model.edges.map(Self.credited) == ["0 0 -"])
        #expect(model.edges.map(\.aliasOnly) == [false])
    }

    @Test("A reference outside a type, to no type, of another bucket or for no stored edge counts nowhere")
    func uncredited() {
        let target = Self.type("Dd")
        let model = Self.model(
            omitted: [],
            split: [],
            edges: [Self.edge(Self.type("Aa"), target)],
            references: [
                Self.reference(nil, .free, target, "Dd"),
                Self.reference(nil, .aaPlain, nil, "Dd", bucket: .module),
                Self.reference(nil, .aaPlain, target, "Dd", bucket: .external),
                Self.reference(nil, .aaPlain, target, "Dd", bucket: nil),
                Self.reference(nil, .aaPlain, Self.type("Cc"), "Cc"),
                Self.reference(nil, .ccBody, target, "Dd")
            ]
        )
        #expect(model.edges.map(Self.credited) == ["0 0 -"])
    }

    @Test("Edges are in the order of their ends, and of two entries for one pair the first is stored")
    func edgeOrder() {
        let second = BuilderJoinModel.DrawnEdge(
            source: Self.type("Cc"),
            target: Self.type("Aa"),
            kinds: [.wrapper],
            targetClass: .view,
            isWeakOrUnowned: true
        )
        let model = Self.model(
            omitted: [],
            split: [],
            edges: [
                Self.edge(Self.type("String"), Self.type("Aa")),
                Self.edge(Self.type("Cc"), Self.type("Dd")),
                Self.edge(Self.type("Cc"), Self.type("Aa")),
                second
            ],
            references: [Self.reference(nil, .ccBody, Self.type("Aa"), "Aa")]
        )
        #expect(model.edges.map(\.source.typePath) == ["Cc", "Cc", "String"])
        #expect(model.edges.map(\.target.typePath) == ["Aa", "Dd", "Aa"])
        #expect(model.edges.map(\.kinds) == [["body"], ["body"], ["body"]])
        #expect(model.edges.map(Self.credited) == ["1 0 \(Sample.one):12", "0 0 -", "0 0 -"])
        #expect(model.warnings.isEmpty)
    }

    @Test(
        "A spelling is an alias when its last part is neither the target's name nor Self",
        arguments: [
            ("Inner", false), ("Bb.Inner", false), ("Lib.Bb.Inner", false), ("Self", false), ("Alias", true),
            ("Lib.Alias", true), ("Inner.Alias", true), ("Bb", true)
        ]
    )
    func aliasSpelling(spelling: String, isAlias: Bool) {
        let ends = (source: Self.type("Aa"), target: Self.type("Bb.Inner"))
        let alias = Self.reference(ends.source, .aaPlain, ends.target, "Alias")
        let model = Self.model(
            omitted: [],
            split: [],
            edges: [Self.edge(ends.source, ends.target)],
            references: [alias, Self.reference(ends.source, .aaPlain, ends.target, spelling)]
        )
        #expect(model.edges.map(\.aliasOnly) == [isAlias])
    }
}

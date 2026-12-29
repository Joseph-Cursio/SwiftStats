//
//  BuilderJoinModelTests+Warnings.swift
//  SwiftStatsCoreTests
//
//  `BuilderJoinModel`'s warnings, by hand, their texts typed from the M7b
//  design's §2.4 and §3.7, and the types stored beside them.
//

@testable import SwiftStatsCore
import Testing

extension BuilderJoinModelTests {
    /// The disagreement warning's text.
    private static let disagreement = "SwiftCodeMetrics and SwiftStats disagree on whether Book is file-scoped"

    /// The warnings, each as `<file or ->|<message>`.
    private static func listed(_ model: BuilderJoinModel) -> [String] {
        model.warnings.map { "\($0.file ?? "-")|\($0.message)" }
    }

    /// The dropped-edge warning for `count` edges.
    private static func dropped(_ count: Int) -> String {
        "-|\(count) SwiftCodeMetrics type edges in Lib name a type that joins no type record; they aren't stored"
    }

    /// The warning for the type `name` that no record joins, in `file`.
    private static func unjoined(_ name: String, in file: String) -> String {
        "SwiftCodeMetrics type \(name) in \(file) joins no type record (inside a macro's arguments?)"
    }

    /// The identity warning, `first` being the file of the half stored.
    private static func shared(_ first: String, _ second: String) -> String {
        "-|SwiftCodeMetrics types Lib.Book @ \(first) and Lib.Book @ \(second)"
            + " map to one identity; the second isn't stored"
    }

    @Test("Edges with an end that isn't stored are counted in one warning, before the type's own")
    func sourceOmitted() {
        let target = Self.type("Dd")
        let model = Self.model(
            omitted: [.ccClass],
            split: [],
            edges: [
                Self.edge(Self.type("Cc"), target),
                Self.edge(Self.type("Aa"), target),
                Self.edge(Self.type("Aa"), Self.type("Cc"))
            ],
            references: [
                Self.reference(Self.type("Cc"), .ccBody, target, "Dd"),
                Self.reference(nil, .ccBody, target, "Dd")
            ]
        )
        #expect(model.types.map(\.identity.typePath) == ["Aa", "Bb", "Bb.Inner", "Book", "Dd", "String"])
        #expect(model.edges.map(\.source) == [Self.identity("Aa")])
        #expect(model.edges.map(Self.credited) == ["0 0 -"])
        #expect(Self.listed(model) == [Self.dropped(2), "-|" + Self.unjoined("Lib.Cc", in: "an unknown file")])
    }

    @Test("An unjoined nested type is named with its path, and one dropped edge reads as the words have it")
    func innerWarning() {
        let model = Self.model(
            omitted: [.innerStruct],
            split: [],
            edges: [Self.edge(Self.type("Bb.Inner"), Self.type("Dd"))],
            references: []
        )
        #expect(Self.listed(model) == [Self.dropped(1), "-|" + Self.unjoined("Lib.Bb.Inner", in: "an unknown file")])
    }

    @Test("A type whose extension alone has a record isn't joined")
    func extensionAlone() {
        let model = Self.model(
            omitted: [.aaStruct],
            split: [],
            edges: [Self.edge(Self.type("Aa"), Self.type("Dd"))],
            references: [Self.reference(nil, .aaExtension, Self.type("Dd"), "Dd")]
        )
        #expect(model.types.contains { $0.identity.typePath == "Aa" } == false)
        #expect(model.edges.isEmpty)
        #expect(Self.listed(model) == [Self.dropped(1), "-|" + Self.unjoined("Lib.Aa", in: "an unknown file")])
    }

    @Test("Extensions whose records are left out warn in the order of their files and lines")
    func extensionsOmitted() {
        let model = Self.model(omitted: [.stringTwo, .aaExtension, .stringOne], split: [], edges: [], references: [])
        let head = "SwiftCodeMetrics extension of"
        #expect(Self.listed(model) == [
            "\(Sample.one)|\(head) String at \(Sample.one):13 joins no extension record",
            "\(Sample.two)|\(head) Aa at \(Sample.two):5 joins no extension record",
            "\(Sample.two)|\(head) String at \(Sample.two):27 joins no extension record"
        ])
        #expect(model.types.map(\.identity.typePath) == ["Aa", "Bb", "Bb.Inner", "Book", "Cc", "Dd"])
    }

    @Test("A group with one extension's record is stored, at its first extension's place")
    func groupHalfOmitted() {
        let group = Self.model(omitted: [.stringOne], split: [], edges: [], references: []).types.last
        #expect(group?.identity == Self.identity("String"))
        #expect(group?.file == Sample.one)
        #expect(group?.line == Sample.base.records[SampleRecord.stringOne.rawValue].line)
    }

    @Test("Both halves of a split Book disagree and share an identity, and the first listed is stored")
    func splitBook() {
        let edges = [
            Self.edge(Self.half(Sample.one), Self.type("Dd")),
            Self.edge(Self.type("Dd"), Self.half(Sample.two))
        ]
        let disagreements = ["\(Sample.one)|\(Self.disagreement)", "\(Sample.two)|\(Self.disagreement)"]
        let model = Self.model(omitted: [], split: [Sample.one, Sample.two], edges: edges, references: [])
        #expect(model.types.map(\.identity) == Self.paths.map(Self.identity))
        #expect(model.types.first { $0.identity.typePath == "Book" }?.file == Sample.one)
        #expect(model.edges.map(\.source.typePath) == ["Book"])
        #expect(Self.listed(model) == [Self.dropped(1), Self.shared(Sample.one, Sample.two)] + disagreements)

        let turned = Self.model(omitted: [], split: [Sample.two, Sample.one], edges: edges, references: [])
        #expect(turned.types.first { $0.identity.typePath == "Book" }?.file == Sample.two)
        #expect(turned.edges.map(\.source.typePath) == ["Dd"])
        #expect(Self.listed(turned) == [Self.dropped(1), Self.shared(Sample.two, Sample.one)] + disagreements)
    }

    @Test("Half of a split Book with no record warns in its file, and the other is stored alone")
    func splitBookHalved() {
        // One.swift's half is listed first, and has no identity to clash.
        let model = Self.model(
            omitted: [.bookOne, .stringOne],
            split: [Sample.one, Sample.two],
            edges: [],
            references: []
        )
        #expect(model.types.first { $0.identity.typePath == "Book" }?.file == Sample.two)
        #expect(Self.listed(model) == [
            "\(Sample.one)|" + Self.unjoined("Lib.Book", in: Sample.one),
            "\(Sample.one)|SwiftCodeMetrics extension of String at \(Sample.one):13 joins no extension record",
            "\(Sample.two)|\(Self.disagreement)"
        ])
    }

    @Test("A split Book with neither record has a warning in each file and nothing stored")
    func splitBookGone() {
        let model = Self.model(
            omitted: [.bookOne, .bookTwo],
            split: [Sample.two, Sample.one],
            edges: [],
            references: []
        )
        #expect(model.types.contains { $0.identity.typePath == "Book" } == false)
        #expect(Self.listed(model) == [Sample.one, Sample.two].map { "\($0)|" + Self.unjoined("Lib.Book", in: $0) })
    }
}

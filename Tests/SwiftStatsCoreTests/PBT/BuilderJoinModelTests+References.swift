//
//  BuilderJoinModelTests+References.swift
//  SwiftStatsCoreTests
//
//  `BuilderJoinModel`'s placing of references, by hand: a function's by the
//  records SwiftStats has, a declaration's by its type's candidate ranges.
//  The places are read off `Sample`'s table.
//

import SwiftCodeMetrics
@testable import SwiftStatsCore
import Testing

extension BuilderJoinModelTests {
    /// What the edge from `source` to `Dd` gets of a reference `source`'s
    /// declarations hold at `place`.
    private static func declared(
        _ source: String,
        at place: SamplePlace,
        omitted: Set<SampleRecord>
    ) -> [String] {
        model(
            omitted: omitted,
            split: [],
            edges: [edge(type(source), type("Dd"))],
            references: [reference(type(source), place, type("Dd"), "Dd")]
        )
        .edges
        .map(credited)
    }

    @Test("A function's reference in Inner is Inner's, or Bb's when Inner's record is left out")
    func innerOmitted() {
        let edges = [Self.edge(Self.type("Bb"), Self.type("Dd")), Self.edge(Self.type("Bb.Inner"), Self.type("Dd"))]
        let references = [
            Self.reference(nil, .outer, Self.type("Dd"), "Dd"),
            Self.reference(nil, .inner, Self.type("Dd"), "Dd")
        ]
        let whole = Self.model(omitted: [], split: [], edges: edges, references: references)
        #expect(whole.edges.map(Self.credited) == ["1 0 \(Sample.one):10", "1 0 \(Sample.one):9"])
        let without = Self.model(omitted: [.innerStruct], split: [], edges: edges, references: references)
        #expect(without.edges.map(\.source) == [Self.identity("Bb")])
        #expect(without.edges.map(Self.credited) == ["2 0 \(Sample.one):9"])
        // With Bb's left out instead, Inner is still a type of its own.
        let outerless = Self.model(omitted: [.bbStruct], split: [], edges: edges, references: references)
        #expect(outerless.edges.map(\.source) == [Self.identity("Bb.Inner")])
        #expect(outerless.edges.map(Self.credited) == ["1 0 \(Sample.one):9"])
    }

    @Test("A function's reference in no record SwiftStats has counts nowhere")
    func recordOmitted() {
        // Aa is still stored: its extension's record alone is left out.
        let model = Self.model(
            omitted: [.aaExtension],
            split: [],
            edges: [Self.edge(Self.type("Aa"), Self.type("Dd"))],
            references: [Self.reference(nil, .aaExtension, Self.type("Dd"), "Dd")]
        )
        #expect(model.edges.map(Self.credited) == ["0 0 -"])
    }

    @Test("A declaration's reference that two ranges hold has no place, and is in an #if when both say so")
    func heldTwice() {
        #expect(Self.declared("Aa", at: .aaPlain, omitted: []) == ["1 0 -"])
        #expect(Self.declared("Aa", at: .aaOneIf, omitted: []) == ["1 0 -"])
        #expect(Self.declared("Aa", at: .aaBothIf, omitted: []) == ["1 1 -"])
        // Both of Book's declarations hold the offset.
        #expect(Self.declared("Book", at: .bookOne, omitted: []) == ["1 0 -"])
    }

    @Test("A range stops being a candidate with its declaration's record, but not with its extension's")
    func candidates() {
        #expect(Self.declared("Book", at: .bookOne, omitted: [.bookTwo]) == ["1 0 \(Sample.one):16"])
        // Row 16 starts at Two.swift's line 31.
        #expect(Self.declared("Book", at: .bookOne, omitted: [.bookOne]) == ["1 0 \(Sample.two):31"])
        #expect(Self.declared("Aa", at: .aaOneIf, omitted: [.aaExtension]) == ["1 0 -"])
    }

    @Test("A declaration's reference that no range holds counts, with no place and in no #if")
    func heldByNone() {
        // The slot is in an #if of both files, neither of them Cc's.
        #expect(Self.declared("Cc", at: .aaBothIf, omitted: []) == ["1 0 -"])
    }

    @Test("A declaration's reference held in the other file alone takes that file, its line and its #if")
    func heldInOtherFile() {
        // Row 12 is Cc's in One.swift, with no #if. In Two.swift it is Aa's
        // extension's, in an #if, and starts at line 23.
        #expect(Self.declared("Aa", at: .ccBody, omitted: []) == ["1 1 \(Sample.two):23"])
    }

    @Test("A reference with a place gives the edge its place whatever stands beside it without one")
    func placedBesideUnplaced() {
        let ends = (source: Self.type("Aa"), target: Self.type("Dd"))
        let model = Self.model(
            omitted: [],
            split: [],
            edges: [Self.edge(ends.source, ends.target)],
            references: [
                Self.reference(ends.source, .aaBothIf, ends.target, "Alias"),
                Self.reference(ends.source, .ccBody, ends.target, "Alias"),
                Self.reference(nil, .aaExtension, ends.target, "Alias")
            ]
        )
        // Row 4 of Two.swift starts at line 7, before row 12.
        #expect(model.edges.map(Self.credited) == ["3 2 \(Sample.two):7"])
        #expect(model.edges.map(\.aliasOnly) == [true])
    }

    @Test("With Book split, each half has its own file's references, and those of the second count nowhere")
    func splitReferences() {
        let target = Self.type("Dd")
        let halves = [Self.half(Sample.one), Self.half(Sample.two)]
        let edges = halves.map { Self.edge($0, target) }
        let references = [
            Self.reference(nil, .bookOne, target, "Dd"),
            Self.reference(nil, .bookTwo, target, "Dd"),
            Self.reference(halves[0], .bookOne, target, "Dd"),
            Self.reference(halves[1], .bookOne, target, "Dd")
        ]
        let model = Self.model(omitted: [], split: [Sample.one, Sample.two], edges: edges, references: references)
        #expect(model.edges.map(Self.credited) == ["2 0 \(Sample.one):16"])
        let turned = Self.model(omitted: [], split: [Sample.two, Sample.one], edges: edges, references: references)
        #expect(turned.edges.map(Self.credited) == ["2 0 \(Sample.two):31"])
        // References to the second half count nowhere either.
        let inward = Self.model(
            omitted: [],
            split: [Sample.one, Sample.two],
            edges: halves.map { Self.edge(Self.type("Aa"), $0) },
            references: halves.map { Self.reference(nil, .aaPlain, $0, "Book") }
        )
        #expect(inward.edges.map(Self.credited) == ["1 0 \(Sample.one):4"])
    }
}

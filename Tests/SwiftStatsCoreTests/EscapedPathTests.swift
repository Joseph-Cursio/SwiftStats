//
//  EscapedPathTests.swift
//  SwiftStatsCoreTests
//
//  Type paths with escaped components (M7b, design §3.2, erratum E12):
//  where they split, which backticks escape a name, and how a path takes a
//  record's spelling.
//

@testable import SwiftStatsCore
import Testing

/// Type paths with escaped components.
@Suite("Escaped type paths")
struct EscapedPathTests {
    /// A path, its components as written and without backticks.
    struct Sample: Sendable {
        /// The path.
        let path: String
        /// Its components as written.
        let written: [String]
        /// Its components without backticks.
        let bare: [String]
    }

    /// Paths plain, escaped and raw, and the shapes at the edges.
    static let samples = [
        Sample(path: "Outer.Inner", written: ["Outer", "Inner"], bare: ["Outer", "Inner"]),
        Sample(path: "`Default`.Inner", written: ["`Default`", "Inner"], bare: ["Default", "Inner"]),
        Sample(path: "`v1.0`.`a b`.Part", written: ["`v1.0`", "`a b`", "Part"], bare: ["v1.0", "a b", "Part"]),
        Sample(path: "`a..b`", written: ["`a..b`"], bare: ["a..b"]),
        Sample(path: "`.`", written: ["`.`"], bare: ["."]),
        Sample(path: "`Bag`<A.B>.Held", written: ["`Bag`<A", "B>", "Held"], bare: ["`Bag`<A", "B>", "Held"]),
        Sample(path: "`\u{301}a`.Part", written: ["`\u{301}a`", "Part"], bare: ["\u{301}a", "Part"]),
        Sample(path: "``", written: ["``"], bare: ["``"]),
        Sample(path: ".Inner", written: ["", "Inner"], bare: ["", "Inner"]),
        Sample(path: "", written: [""], bare: [""])
    ]

    @Test(
        "a path splits at the dots outside backticks, and a component loses only the pair around it",
        arguments: samples
    )
    func components(sample: Sample) {
        #expect(EscapedPath.components(of: sample.path) == sample.written)
        #expect(EscapedPath.bareComponents(of: sample.path) == sample.bare)
        #expect(CrossCheckReference.components(of: sample.path) == sample.written)
        #expect(CrossCheckReference.names(of: sample.path) == sample.bare)
    }

    @Test("a path is spelled as a name spells it from the last component back, and as the fallback before that")
    func spelled() {
        let names = ["Outer", "Type", "Inner"]
        let fallback = ["`Outer`", "Type", "Inner"]
        let spell = { (written: String) in EscapedPath.spelled(names, as: written, fallback: fallback) }

        #expect(spell("Lib.Outer.`Type`.`Inner`") == ["Outer", "`Type`", "`Inner`"])
        #expect(spell("Alias.Inner") == ["`Outer`", "Type", "Inner"])
        #expect(spell("`Outer`.Alias.`Inner`") == ["`Outer`", "Type", "`Inner`"])
        #expect(spell("Another") == fallback)
    }

    @Test("the last names that splitting at their dots gives a path stand for it, and none do when it splits none")
    func splitNames() {
        #expect(EscapedPath.names(splitAs: ["v1", "0"], in: "`v1.0`") == ["v1.0"])
        #expect(EscapedPath.names(splitAs: ["v1", "0", "Plain"], in: "Lib.`v1.0`.Plain") == ["v1.0", "Plain"])
        #expect(EscapedPath.names(splitAs: ["a", "b"], in: "`a..b`") == ["a..b"])
        #expect(EscapedPath.names(splitAs: ["v1", "0"], in: "v1.`0`").isEmpty)
        #expect(EscapedPath.names(splitAs: ["v1", "0"], in: "Alias").isEmpty)
        #expect(EscapedPath.names(splitAs: ["Away"], in: "`Away`").isEmpty)
    }
}

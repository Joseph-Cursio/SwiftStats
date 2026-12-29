//
//  SyntaxTypeJoinTests+AliasSpelling.swift
//  SwiftStatsCoreTests
//
//  Rare spellings of a type reference (M7b, design §2.4, §3.6, erratum
//  E12): what the source at its offset says of its last name, in files
//  with names in backticks or in two files that hold the offset.
//

@testable import SwiftStatsCore
import Testing

/// Whether a reference spells its type through a typealias, and which
/// files spell it, read from the source.
extension SyntaxTypeJoinTests {
    /// The edges `built` stores from the type at `path`.
    private static func edges(of built: SyntaxCouplingBuilder.Built, from path: String) -> [SyntaxTypeEdge] {
        built.report.typeEdges.filter { $0.source.typePath == path }
    }

    /// Both references are at one offset, which lies in the type's code in
    /// both files: one file has `` `a.b.Foo` `` there, the other
    /// ``a.`b.Foo` ``. Neither can be picked, and the text ends in `.Foo`.
    @Test("a reference that two files spell at its offset with other last names is read by its text")
    func aliasSpelledTwoWays() throws {
        let harness = try SyntaxCouplingHarness.files([
            (name: "A.swift", source: "struct Two { var theFirstOfTwo: `a.b.Foo` }\nstruct Foo {}\n"
                + "typealias `a.b.Foo` = Foo\nenum a { typealias `b.Foo` = Foo }\n"),
            (name: "B.swift", source: "extension Two { static var two: a.`b.Foo`? }\n")
        ])
        let edges = Self.edges(of: harness.built(), from: "Two")

        #expect(edges.map(\.target.typePath) == ["Foo"])
        #expect(edges.map(\.references) == [2])
        #expect(edges.map(\.line) == [nil])
        #expect(edges.map(\.aliasOnly) == [false])
    }

    @Test("a qualified name whose last part is `Self` isn't read as an alias, and a qualified typealias is")
    func qualifiedSelf() throws {
        let harness = try SyntaxCouplingHarness.single(
            "enum Out { struct Foo {}; typealias `Self` = Foo; typealias Other = Foo }\n"
                + "struct Named { var one: Out.`Self` }\nstruct Aliased { var one: Out.Other }\n"
        )
        let built = harness.built()

        #expect(Self.edges(of: built, from: "Named").map(\.aliasOnly) == [false])
        #expect(Self.edges(of: built, from: "Aliased").map(\.aliasOnly) == [true])
    }

    /// At the reference's offset the other file has `var two`, which the
    /// name begins and ends with, but for the letter between.
    @Test("a file whose tokens only begin and end a reference's name doesn't spell it")
    func nameBegunInOtherFile() throws {
        let harness = try SyntaxCouplingHarness.files([
            (name: "A.swift", source: "struct Two {\n#if X\nvar one: varXtwo\n#endif\n}\nstruct varXtwo {}\n"),
            (name: "B.swift", source: "extension Two { /* padded */var two: Int { 1 } }\n")
        ])
        let edges = Self.edges(of: harness.built(), from: "Two")

        #expect(edges.map(\.target.typePath) == ["varXtwo"])
        #expect(edges.map(\.line) == [nil])
        #expect(edges.map(\.conditionalReferences) == [1])
    }
}

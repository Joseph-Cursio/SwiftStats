//
//  SyntaxTypeJoinTests+EscapedNames.swift
//  SwiftStatsCoreTests
//
//  Types declared with an escaped name (M7b, design §3.2, §3.6, erratum
//  E12): they join their records, and their stored paths are spelled as
//  their records spell them.
//

@testable import SwiftStatsCore
import Testing

/// A type record's name keeps the backticks its declaration writes, and
/// SwiftCodeMetrics' path has none. The join compares the names without
/// them, component by component, and the stored path is SwiftCodeMetrics'
/// spelled as the primary record's name spells it, so it is M7's
/// `TypeIdentity` wherever a plain name's would be. Before erratum E12 such
/// a type joined nothing: no values were stored, its edges were dropped and
/// the scan warned.
extension SyntaxTypeJoinTests {
    /// A source of target `Lib` with escaped names, and what is stored.
    struct EscapedSource: Sendable, CustomTestStringConvertible {
        /// What it shows.
        let title: String
        /// The text of the target's one file.
        let text: String
        /// The stored types but `Other`, in identity order.
        let types: [String]
        /// The stored edges, as `source -> target`, in identity order.
        let edges: [String]

        /// The title.
        var testDescription: String {
            title
        }
    }

    /// The type every source's edges end at.
    static let other = "struct Other {}\n"

    /// Escaped names where a nominal type, a nested one or a local one is
    /// declared.
    static let declaredSources = [
        EscapedSource(
            title: "a nominal type",
            text: "struct `Default` { var other: Other? }\n" + other,
            types: ["`Default`"],
            edges: ["`Default` -> Other"]
        ),
        EscapedSource(
            title: "nested types, the outer one, the inner one or both escaped",
            text: "enum `Default` { struct Inner { var other: Other? }\nstruct `Type` { var other: Other? } }\n"
                + "enum Outer { struct `default` { var other: Other? } }\n" + other,
            types: ["Outer", "Outer.`default`", "`Default`", "`Default`.Inner", "`Default`.`Type`"],
            edges: ["Outer.`default` -> Other", "`Default`.Inner -> Other", "`Default`.`Type` -> Other"]
        ),
        EscapedSource(
            title: "local types in an escaped function and in an initial value",
            text: "func `repeat`() { struct `Local` { struct `in` { var other: Other? } } }\n"
                + "enum Holder { static let made: Int = { struct `Made` { var other: Other? }; return 1 }() }\n"
                + other,
            types: ["Holder", "`Local`", "`Local`.`in`", "`Made`"],
            edges: ["`Local`.`in` -> Other", "`Made` -> Other"]
        ),
        EscapedSource(
            title: "raw identifiers holding a space or dots, beside the types the dots would name",
            text: "struct `my type` { var other: Other? }\n"
                + "enum `v1.0` { struct Part { var other: Other? }; struct `a.b` { var other: Other? } }\n"
                + "enum v1 { enum `0` { struct Part { var other: Other? } } }\n" + other,
            types: ["`my type`", "`v1.0`", "`v1.0`.Part", "`v1.0`.`a.b`", "v1", "v1.`0`", "v1.`0`.Part"],
            edges: [
                "`my type` -> Other", "`v1.0`.Part -> Other", "`v1.0`.`a.b` -> Other", "v1.`0`.Part -> Other"
            ]
        ),
        EscapedSource(
            title: "two declarations whose names differ only by backticks, spelled as the first",
            text: "#if FIRST\nstruct `Both` { var other: Other? }\n#else\nstruct Both { var other: Other? }\n#endif\n"
                + "#if FIRST\nstruct Flip { var other: Other? }\n#else\nstruct `Flip` { var other: Other? }\n#endif\n"
                + other,
            types: ["Flip", "`Both`"],
            edges: ["Flip -> Other", "`Both` -> Other"]
        )
    ]

    /// Escaped names reached through an extension.
    static let extendedSources = [
        EscapedSource(
            title: "an extension spelling the type as its declaration does, alone or after its module",
            text: "struct `Default` {}\nextension `Default` { struct Inner { var other: Other? } }\n"
                + "extension Lib.`Default` { struct `in` { var other: Other? } }\n" + other,
            types: ["`Default`", "`Default`.Inner", "`Default`.`in`"],
            edges: ["`Default`.Inner -> Other", "`Default`.`in` -> Other"]
        ),
        EscapedSource(
            title: "an extension naming the type by a typealias or with arguments: the type's own spelling",
            text: "struct `Default` {}\ntypealias Alias = `Default`\n"
                + "extension Alias { struct Inner { var other: Other? } }\n"
                + "struct `Bag`<Element> {}\nextension `Bag`<Int> { struct Held { var other: Other? } }\n" + other,
            types: ["`Bag`", "`Bag`.Held", "`Default`", "`Default`.Inner"],
            edges: ["`Bag`.Held -> Other", "`Default`.Inner -> Other"]
        ),
        EscapedSource(
            title: "an extension spelling the type without its declaration's backticks, or with ones it lacks",
            text: "struct `Loose` {}\nextension Loose { struct Pin { var other: Other? } }\n"
                + "struct Tight {}\nextension `Tight` { struct Pin { var other: Other? } }\n" + other,
            types: ["Loose.Pin", "Tight", "`Loose`", "`Tight`.Pin"],
            edges: ["Loose.Pin -> Other", "`Tight`.Pin -> Other"]
        ),
        EscapedSource(
            title: "an extension of another module's type: the group keeps SwiftCodeMetrics' path",
            text: "import Far\nextension `Away` { struct `Tag` { var other: Other? } }\n"
                + "extension Away { func one() -> Other { Other() } }\n" + other,
            types: ["Away (extension group)", "`Away`.`Tag`"],
            edges: ["Away -> Other", "`Away`.`Tag` -> Other"]
        ),
        EscapedSource(
            title: "another module's type with dots in its name, which SwiftCodeMetrics splits there",
            text: "import Far\nextension `v1.0` { struct `Tag` { var other: Other? }; enum Plain {} }\n"
                + "extension `v1.0`.Plain { struct `Deep` { var other: Other? } }\n"
                + "extension `a..b`.`c.d` { struct Part { var other: Other? } }\n"
                + "extension v2.`0` { struct Part { var other: Other? } }\n" + other,
            types: [
                "`a..b`.`c.d`.Part", "`v1.0`.Plain", "`v1.0`.Plain.`Deep`", "`v1.0`.`Tag`",
                "a.b.c.d (extension group)", "v1.0 (extension group)", "v1.0.Plain (extension group)",
                "v2.0 (extension group)", "v2.`0`.Part"
            ],
            edges: [
                "`a..b`.`c.d`.Part -> Other", "`v1.0`.Plain.`Deep` -> Other", "`v1.0`.`Tag` -> Other",
                "v2.`0`.Part -> Other"
            ]
        )
    ]

    /// `text` without any backtick.
    static func plain(_ text: String) -> String {
        text.replacing("`", with: "")
    }

    /// The nominal types `built` stores, each by its target, path and file.
    static func stored(_ built: SyntaxCouplingBuilder.Built) -> Set<TypeIdentity> {
        let nominal = built.report.types.filter { $0.kindClass == .nominal }
        return Set(nominal.map { TypeIdentity(module: $0.module, typePath: $0.typePath, typeFile: $0.typeFile) })
    }

    /// `harness`'s type records, extensions aside, as M7 names them.
    static func recorded(_ harness: SyntaxCouplingHarness) -> Set<TypeIdentity> {
        let scoped = harness.collected.fileScopedTypes
        let records = harness.collected.types.filter { $0.kind != .extensionDeclaration }
        return Set(records.map { TypeIdentity($0, fileScopedTypes: scoped[$0.file] ?? []) })
    }

    @Test(
        "a type with an escaped name joins its record, and its path is spelled as the record spells it",
        arguments: declaredSources + extendedSources
    )
    func escapedNamesJoin(source: EscapedSource) throws {
        let built = try SyntaxCouplingHarness.single(source.text).built()
        let types = built.report.types.map { type in
            type.typePath + (type.kindClass == .group ? " (extension group)" : "")
        }
        let edges = built.report.typeEdges.map { "\($0.source.typePath) -> \($0.target.typePath)" }

        #expect(types.filter { $0 != "Other" } == source.types)
        #expect(edges == source.edges)
        #expect(built.warnings.allSatisfy { $0.message.hasPrefix("local type Made in ") })
    }

    @Test("an escaped type's values and edges are a plain one's, its path aside")
    func escapedValues() throws {
        let text = "enum `Default` { struct Inner { var other: Other?; func get() -> Other? { other } } }\n"
            + "final class `Left` { var right: `Right`? }\nfinal class `Right` { var left: `Left`? }\n" + Self.other
        let escaped = try SyntaxCouplingHarness.single(text).built().report
        let plain = try SyntaxCouplingHarness.single(Self.plain(text)).built().report
        let values = { (type: SyntaxTypeValues) in
            [type.nom, type.noa, type.wmcCognitive, type.ceTotal, type.ceFamily, type.caWithinModule, type.line]
        }
        let named = { (report: SyntaxCouplingReport) in
            Dictionary(uniqueKeysWithValues: report.types.map { (Self.plain($0.typePath), values($0)) })
        }
        let members = escaped.typeCycles.flatMap(\.members)
        let cyclic = escaped.types.filter { $0.cycle == 1 }

        #expect(named(escaped) == named(plain))
        #expect(escaped.typeEdges.map(\.references) == plain.typeEdges.map(\.references))
        #expect(members.map(\.typePath) == ["`Left`", "`Right`"])
        #expect(cyclic.map(\.typePath) == ["`Left`", "`Right`"])
    }

    @Test("an escaped private type is file-scoped, and each file's keeps its own record")
    func escapedFileScope() throws {
        let harness = try SyntaxCouplingHarness.files([
            (name: "One.swift", source: "private enum `Hidden` { struct `case` { var other: Other? } }\n" + Self.other),
            (name: "Two.swift", source: "private enum Hidden { struct `case` {} }\nprivate struct `a..b` {}\n")
        ])
        let built = harness.built()
        let found = built.report.types.map { "\($0.typePath) \($0.typeFile)" }

        #expect(found == [
            "Hidden Sources/Lib/Two.swift", "Hidden.`case` Sources/Lib/Two.swift", "Other ",
            "`Hidden` Sources/Lib/One.swift", "`Hidden`.`case` Sources/Lib/One.swift",
            "`a..b` Sources/Lib/Two.swift"
        ])
        #expect(built.warnings.isEmpty)
    }

    @Test("a local type's localTo is the record key of its function, escaped names and all")
    func escapedLocalTo() throws {
        let harness = try SyntaxCouplingHarness.single(
            "struct `Default` { func `while`() { struct `Local` {} } }\n"
                + "extension `Default` { func two() { struct One {} } }\n"
        )
        let built = harness.built()
        let locals = built.report.types.filter { $0.localTo.isEmpty == false }

        #expect(locals.map(\.typePath) == ["One", "`Local`"])
        #expect(locals.map(\.localTo) == ["Lib::`Default`::func two()", "Lib::`Default`::func `while`()"])
        #expect(built.warnings.isEmpty)
    }

    /// M7 names a type by its record, so the two sides of the cross-check
    /// hold one key for each type. An extension that names its type another
    /// way (`Lib.`, a typealias, arguments) gives the record another path,
    /// for plain names too, so those sources aren't here.
    @Test(
        "each stored nominal type's target, path and file are M7's identity of its record",
        arguments: [0, 1, 2, 3].map { declaredSources[$0] } + [2, 3, 4].map { extendedSources[$0] }
    )
    func escapedIdentities(source: EscapedSource) throws {
        let text = source.text + "private struct `Hidden` {}\n"
        let harness = try SyntaxCouplingHarness.single(text)

        #expect(Self.stored(harness.built()) == Self.recorded(harness))
    }

    @Test("a reference to a type whose name holds a dot isn't read as a typealias's")
    func rawIdentifierReference() throws {
        let harness = try SyntaxCouplingHarness.single(
            "enum Outer { struct `a.b` {} }\nstruct `v1.0` {}\ntypealias Old = `v1.0`\n"
                + "struct Uses { var one: Outer.`a.b`?; var two: `v1.0`? }\nstruct Far { var old: Old? }\n"
        )
        let built = harness.built()
        let edges = built.report.typeEdges.map { "\($0.source.typePath) -> \($0.target.typePath) \($0.aliasOnly)" }

        #expect(edges == ["Far -> `v1.0` true", "Uses -> Outer.`a.b` false", "Uses -> `v1.0` false"])
        #expect(TypeReferenceAttribution.spellsThroughAlias("Outer.a.b", name: "a.b") == false)
        #expect(TypeReferenceAttribution.spellsThroughAlias("b", name: "a.b"))
    }

    @Test("""
        a typealias whose raw name ends in a dot and its target's name, or in `.Self`, is read as an alias, and a \
        qualified name isn't, whatever stands between its parts
        """)
    func aliasNamedWithDot() throws {
        let harness = try SyntaxCouplingHarness.single(
            """
            enum Out { struct Foo {}; struct `v1.0` {} }
            enum Box<T> { struct Foo {}; typealias `t.Foo` = Out.Foo }
            typealias `t.Foo` = Out.Foo
            typealias `t.Self` = Out.Foo
            typealias `T.Foo` = Out.Foo
            struct Alias { var one: `t.Foo`; var two: [`t.Foo`?] }
            struct AliasSelf { var one: `t.Self` }
            struct Body { func run() { let one: `t.Foo`? = nil; _ = one } }
            struct Call { func run() { _ = `T.Foo`() } }
            struct CallPlain { func run() { _ = Out.Foo() } }
            struct Both { var one: Out.Foo; var two: `t.Foo` }
            struct Plain { var one: Out.Foo }
            struct Escaped { var one: `Out`.`Foo` }
            struct Selected { var one: Lib::Out.Foo }
            struct Spaced { var one: Out /* `t.Foo` */ . Foo }
            struct AliasSelected { var one: Lib::`t.Foo` }
            struct AliasGeneric { var one: Box<(Int) -> Int>.`t.Foo` }
            struct Generic { var one: Box<(Int) -> Out.`v1.0`>.Foo }
            """
        )
        let aliases = harness.built().report.typeEdges.map { edge in
            "\(edge.source.typePath) -> \(edge.target.typePath) \(edge.references) \(edge.aliasOnly)"
        }

        #expect(aliases == [
            "Alias -> Out.Foo 2 true", "AliasGeneric -> Out.Foo 1 true", "AliasSelected -> Out.Foo 1 true",
            "AliasSelf -> Out.Foo 1 true", "Body -> Out.Foo 1 true", "Both -> Out.Foo 2 false",
            "Box -> Out.Foo 1 false", "Call -> Out.Foo 1 true", "CallPlain -> Out.Foo 1 false",
            "Escaped -> Out.Foo 1 false", "Generic -> Box.Foo 1 false", "Generic -> Out.`v1.0` 1 false",
            "Plain -> Out.Foo 1 false", "Selected -> Out.Foo 1 false", "Spaced -> Out.Foo 1 false"
        ])
    }

    @Test("a reference whose offset lies in its type's code in two files is read as an alias where a file spells it")
    func aliasAtOffsetOfTwoFiles() throws {
        let harness = try SyntaxCouplingHarness.files([
            (name: "A.swift", source: "struct Two { var one: `t.Foo` }\nenum Out { struct Foo {} }\n"
                + "typealias `t.Foo` = Out.Foo\n"),
            (name: "B.swift", source: "extension Two { func \(String(repeating: "a", count: 40))() {} } // `\n")
        ])
        let edges = harness.built().report.typeEdges

        #expect(edges.map(\.target.typePath) == ["Out.Foo"])
        #expect(edges.map(\.aliasOnly) == [true])
        #expect(edges.map(\.line) == [nil])
    }
}

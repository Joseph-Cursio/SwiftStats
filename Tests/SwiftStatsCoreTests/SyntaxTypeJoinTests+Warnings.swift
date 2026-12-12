//
//  SyntaxTypeJoinTests+Warnings.swift
//  SwiftStatsCoreTests
//
//  Each warning of design §3.7 the type join and the builder give, raised
//  on purpose by editing a walk over one or two source texts: a type
//  whose record is left out, a record whose type is left out, an
//  extension record with no fact and a fact with no record, the edges a
//  left-out type drops, a left-out local type named with its function, a
//  local type whose function joins no record, two types with one
//  identity (named by target, a dashed one included), and a kind or file
//  scope the two tools read differently; the warnings sorted by file,
//  line and message. Also the claimant rules: an internal and a private
//  type of one name, local types of nested functions in either
//  SwiftCodeMetrics order and three deep in mixed source order, and
//  same-named locals at one offset of two files; and the raw-value
//  mappers, on every SwiftCodeMetrics case and a value none names, warned
//  once. This file imports SwiftCodeMetrics, so it spells none of the
//  four names both modules declare.
//

import SwiftCodeMetrics
@testable import SwiftStatsCore
import Testing

extension SyntaxTypeJoinTests {
    /// The file of a one-file `Lib`.
    private static let file = "Sources/Lib/File.swift"

    @Test("a type whose record is left out isn't stored, and its edges are dropped, both warned")
    func typeWithNoRecord() throws {
        var harness = try SyntaxCouplingHarness.single("struct Alpha {\n    let beta: Beta\n}\n\nstruct Beta {}\n")
        harness.dropTypes { $0.name == "Beta" }
        let built = harness.built()

        #expect(built.report.types.map(\.typePath) == ["Alpha"])
        #expect(built.report.typeEdges.isEmpty)
        #expect(built.warnings == [
            ScanWarning(
                file: nil,
                message: "1 SwiftCodeMetrics type edges in Lib name a type that joins no type record; "
                    + "they aren't stored"
            ),
            ScanWarning(
                file: nil,
                message: "SwiftCodeMetrics type Lib.Beta in an unknown file joins no type record "
                    + "(inside a macro's arguments?)"
            )
        ])
    }

    @Test("a record whose type is left out warns, and the kinds the tools read differently warn")
    func recordWithNoTypeAndKind() throws {
        var harness = try SyntaxCouplingHarness.single("struct Alpha {}\n\nstruct Beta {}\n")
        harness.editAnalysis(of: "Lib") { analysis in
            analysis.types.removeAll { $0.key.path == ["Alpha"] }
            for index in analysis.types.indices {
                if let classKind = type(of: analysis.types[index].kind).init(rawValue: "class") {
                    analysis.types[index].kind = classKind
                }
            }
        }
        let built = harness.built()

        #expect(built.report.types.map(\.typePath) == ["Beta"])
        #expect(built.report.types.first?.kind == .classType)
        #expect(built.warnings == [
            ScanWarning(
                file: Self.file,
                message: "type Lib.Alpha in Sources/Lib/File.swift has no SwiftCodeMetrics type"
            ),
            ScanWarning(file: Self.file, message: "SwiftCodeMetrics reads Lib.Beta as class and SwiftStats as struct")
        ])
    }

    @Test("an extension record with no fact and a fact with no record each warn with the line")
    func extensionWithoutPartner() throws {
        let source = "struct Alpha {}\n\nextension Alpha {\n    func one() {}\n}\n"
        var noFact = try SyntaxCouplingHarness.single(source)
        noFact.editAnalysis(of: "Lib") { analysis in
            for index in analysis.types.indices {
                analysis.types[index].extensions = []
            }
        }
        var noRecord = try SyntaxCouplingHarness.single(source)
        noRecord.dropTypes { $0.kind == .extensionDeclaration }

        #expect(noFact.built().warnings == [
            ScanWarning(
                file: Self.file,
                message: "extension of Alpha at Sources/Lib/File.swift:3 joins no SwiftCodeMetrics extension"
            )
        ])
        #expect(noRecord.built().warnings == [
            ScanWarning(
                file: Self.file,
                message: "SwiftCodeMetrics extension of Alpha at Sources/Lib/File.swift:3 joins no extension record"
            )
        ])
    }

    @Test("a local type whose function joins no record keeps SwiftCodeMetrics' key, mapped, and warns")
    func localFallback() throws {
        let source = "func outer() -> Int {\n    struct Inner {\n        let size = 1\n    }\n"
            + "    return Inner().size\n}\n"
        var harness = try SyntaxCouplingHarness.single(source)
        harness.droppedRecords = ["Lib::func outer() -> Int"]
        let built = harness.built()
        let joined = try SyntaxCouplingHarness.single(source).built()

        #expect(joined.report.types.map(\.localTo) == ["Lib::func outer() -> Int"])
        #expect(joined.warnings.isEmpty)
        #expect(built.report.types.map(\.localTo) == ["Lib::func outer() -> Int"])
        #expect(built.report.types.map(\.line) == [2])
        #expect(built.warnings == [
            ScanWarning(
                file: Self.file,
                message: "local type Inner in Sources/Lib/File.swift: its enclosing function joins no record, "
                    + "so its identity uses SwiftCodeMetrics' key"
            )
        ])
    }

    @Test(
        "two types that map to one identity store the first, named by target, and SwiftCodeMetrics' file scope warns",
        arguments: ["Lib", "coupling-lib"]
    )
    func sharedIdentity(target: String) throws {
        let directory = "Sources/\(target)"
        var harness = try SyntaxCouplingHarness.targets([
            target: [(name: "One.swift", source: "struct Book {}\n"), (name: "Two.swift", source: "struct Book {}\n")]
        ])
        harness.editAnalysis(of: target) { analysis in
            guard let book = analysis.types.first else {
                return
            }
            var first = book
            first.key = TypeKey(module: book.key.module, path: book.key.path, file: "\(directory)/One.swift")
            var second = book
            second.key = TypeKey(module: book.key.module, path: book.key.path, file: "\(directory)/Two.swift")
            analysis.types = [first, second]
        }
        let built = harness.built()
        let book = try #require(built.report.types.first)

        #expect(built.report.types.count == 1)
        #expect(book.module == target)
        #expect(book.file == "\(directory)/One.swift")
        #expect(book.typeFile.isEmpty)
        #expect(built.warnings == [
            ScanWarning(
                file: nil,
                message: "SwiftCodeMetrics types \(target).Book @ \(directory)/One.swift "
                    + "and \(target).Book @ \(directory)/Two.swift map to one identity; the second isn't stored"
            ),
            ScanWarning(
                file: "\(directory)/One.swift",
                message: "SwiftCodeMetrics and SwiftStats disagree on whether Book is file-scoped"
            ),
            ScanWarning(
                file: "\(directory)/Two.swift",
                message: "SwiftCodeMetrics and SwiftStats disagree on whether Book is file-scoped"
            )
        ])
    }

    @Test(
        "an internal and a private type of one name are two identities, whichever SwiftCodeMetrics lists first",
        arguments: [false, true]
    )
    func internalAndPrivateTwins(reversed: Bool) throws {
        var harness = try SyntaxCouplingHarness.files([
            (name: "One.swift", source: "struct Book {}\n"),
            (name: "Two.swift", source: "private struct Book {}\n")
        ])
        harness.editAnalysis(of: "Lib") { analysis in
            #expect(analysis.types.map(\.key.file) == [nil, "Sources/Lib/Two.swift"])
            if reversed {
                analysis.types.reverse()
            }
        }
        let built = harness.built()

        #expect(built.report.types.map(\.typeFile) == ["", "Sources/Lib/Two.swift"])
        #expect(built.report.types.map(\.file) == ["Sources/Lib/One.swift", "Sources/Lib/Two.swift"])
        #expect(built.warnings.isEmpty)
    }

    @Test(
        "a local type of a nested function joins the innermost function, whichever SwiftCodeMetrics lists first",
        arguments: [false, true]
    )
    func nestedLocals(reversed: Bool) throws {
        let source = "func outer() -> Int {\n    struct Box {\n        let size = 1\n    }\n"
            + "    func inner() -> Int {\n        struct Box {\n            let size = 2\n        }\n"
            + "        return Box().size\n    }\n    return Box().size + inner()\n}\n"
        var harness = try SyntaxCouplingHarness.single(source)
        if reversed {
            harness.editAnalysis(of: "Lib") { $0.types.reverse() }
        }
        let built = harness.built()

        #expect(built.report.types.map(\.localTo) == [
            "Lib::func outer() -> Int",
            "Lib::func outer() -> Int / func inner() -> Int"
        ])
        #expect(built.report.types.map(\.line) == [2, 6])
        #expect(built.warnings.isEmpty)
    }

    @Test("three nested functions' locals of one name, in mixed source order, each join their own function")
    func nestedLocalsInMixedOrder() throws {
        // The locals come middle's, inner's, outer's in source order, so
        // their functions' sizes are neither rising nor falling.
        let source = """
            struct Host {
                func outer() {
                    func middle() {
                        struct Box {}
                        func inner() {
                            struct Box {}
                        }
                    }
                    struct Box {}
                }
            }

            """
        let built = try SyntaxCouplingHarness.single(source).built()
        let outer = "Lib::Host::func outer()"

        #expect(built.report.types.map(\.localTo) == [
            outer, "\(outer) / func middle()", "\(outer) / func middle() / func inner()", ""
        ])
        #expect(built.report.types.map(\.line) == [9, 4, 6, 1])
        #expect(built.warnings.isEmpty)
    }

    @Test("same-named locals in two files, at the same offsets, each join the one in their function's file")
    func sameOffsetLocalsInTwoFiles() throws {
        let harness = try SyntaxCouplingHarness.files([
            (name: "One.swift", source: "struct Aa {\n    func run() {\n        struct Box {}\n    }\n}\n"),
            (name: "Two.swift", source: "struct Bb {\n    func run() {\n        struct Box {}\n    }\n}\n")
        ])
        let built = harness.built()

        #expect(built.report.types.map(\.localTo) == ["", "", "Lib::Aa::func run()", "Lib::Bb::func run()"])
        #expect(built.report.types.map(\.file) == [
            "Sources/Lib/One.swift", "Sources/Lib/Two.swift", "Sources/Lib/One.swift", "Sources/Lib/Two.swift"
        ])
        #expect(built.warnings.isEmpty)
    }

    @Test("a local type whose record is left out isn't stored, and its warning names its function")
    func localWithNoRecord() throws {
        let source = "struct Host {\n    func run() {\n        struct Box {}\n    }\n}\n"
        var harness = try SyntaxCouplingHarness.single(source)
        harness.dropTypes { $0.name == "Box" }
        let built = harness.built()

        #expect(built.report.types.map(\.typePath) == ["Host"])
        #expect(built.warnings == [
            ScanWarning(
                file: Self.file,
                message: "SwiftCodeMetrics type Lib.Box local to Lib::Host::func run() in Sources/Lib/File.swift "
                    + "joins no type record (inside a macro's arguments?)"
            )
        ])
    }

    @Test("a private type in each of two files is two identities, by file, with no warning")
    func fileScopedTwins() throws {
        let harness = try SyntaxCouplingHarness.files([
            (name: "One.swift", source: "private struct Book {}\n"),
            (name: "Two.swift", source: "private struct Book {}\n")
        ])
        let built = harness.built()

        #expect(built.report.types.map(\.typeFile) == ["Sources/Lib/One.swift", "Sources/Lib/Two.swift"])
        #expect(built.warnings.isEmpty)
    }

    @Test("every SwiftCodeMetrics raw value maps, and one no case names gives the warning's words")
    func rawValues() throws {
        let kinds = ["actor", "class", "enum", "extension_group", "protocol", "struct"]
        let edgeKinds = [
            "body", "case_payload", "conformance", "constraint", "inheritance",
            "refinement", "signature", "stored_property", "typealias", "wrapper"
        ]
        let reasons = ["fewer_than_two_members", "no_state_use", "no_stored_properties", "not_applicable_kind"]
        let sample = try SyntaxCouplingHarness.single("struct Alpha {}\n").syntax.modules[0].analysis.types[0]
        let typeKind = type(of: sample.kind)

        #expect(kinds.allSatisfy { raw in
            typeKind.init(rawValue: raw) != nil && SyntaxCouplingBuilder.kind(raw)?.rawValue == raw
        })
        #expect(edgeKinds.allSatisfy { raw in
            EdgeKind(rawValue: raw) != nil && SyntaxCouplingBuilder.edgeKind(raw)?.rawValue == raw
        })
        #expect(["concrete", "namespace", "protocol", "view"].allSatisfy { raw in
            TargetClass(rawValue: raw) != nil && SyntaxCouplingBuilder.targetClass(raw)?.rawValue == raw
        })
        #expect(reasons.allSatisfy { raw in
            CohesionNullReason(rawValue: raw) != nil && SyntaxCouplingBuilder.nullReason(raw)?.rawValue == raw
        })
        #expect(SyntaxCouplingBuilder.kind("record") == nil)
        #expect(SyntaxCouplingBuilder.edgeKind("record") == nil)
        let unknown = SyntaxCouplingBuilder.unknown("edge kind", "record")
        #expect(unknown.message == "unknown SwiftCodeMetrics edge kind \"record\"")
        #expect(unknown.file.isEmpty)
    }

    @Test("an unknown raw value warns once however often it comes; other warnings are all kept")
    func unknownOnce() {
        let unknown = SyntaxCouplingBuilder.unknown("edge kind", "record")
        let other = FunctionCouplingMapper.Problem(file: Self.file, line: 3, message: "kept twice")
        let warnings = SyntaxCouplingBuilder.warnings(of: [other, unknown, other, unknown, unknown])

        #expect(warnings == [
            ScanWarning(file: nil, message: "unknown SwiftCodeMetrics edge kind \"record\""),
            ScanWarning(file: Self.file, message: "kept twice"),
            ScanWarning(file: Self.file, message: "kept twice")
        ])
    }
}

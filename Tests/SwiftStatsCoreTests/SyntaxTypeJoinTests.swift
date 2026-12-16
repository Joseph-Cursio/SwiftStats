//
//  SyntaxTypeJoinTests.swift
//  SwiftStatsCoreTests
//
//  SwiftCodeMetrics' types joined to the type records (M7b, design §3.2–
//  §3.9, §9.2; step 4), on the Coupling fixture: every nominal type joins,
//  `Probe`'s two same-key records are one type with a primary and no
//  warning, extension facts join their records by position (one made to
//  start inside its record, a synthetic shape, by the innermost holding
//  it), `String` and `Swift.String` are one group, `String.Tag` and
//  `Ledger.Note` join by their expected paths, local types take their
//  function's SwiftStats key, the two `Collector`s keep distinct
//  identities, and every joined record's SwiftCodeMetrics key equals
//  SwiftStats' but the `where`-comma member's. Also the offsets of
//  positions in trees with each line break and a byte order mark, against
//  swift-syntax's converter. The warnings are in
//  `SyntaxTypeJoinTests+Warnings.swift`.
//

import Foundation
import SwiftCodeMetrics
import SwiftParser
@testable import SwiftStatsCore
import SwiftSyntax
import Testing

/// SwiftCodeMetrics' types joined to the type records.
@Suite("Syntax type join")
struct SyntaxTypeJoinTests {
    /// The Coupling fixture's syntax coupling, built as a scan builds it.
    static func fixture() throws -> SyntaxCouplingBuilder.Built {
        try SyntaxCouplingHarness.coupling().built()
    }

    /// The type of `report` in target `module` at `path`, those of every
    /// `localTo`.
    static func types(_ path: String, in module: String, of report: SyntaxCouplingReport) -> [SyntaxTypeValues] {
        report.types.filter { $0.module == module && $0.typePath == path }
    }

    @Test("the harness builds what the scan's measurements hold, and the fixture warns of nothing")
    func harnessMatchesScan() throws {
        let harness = try SyntaxCouplingHarness.coupling()
        let built = harness.built()

        #expect(built.report == harness.measured.coupling.report)
        #expect(built.moduleValues == harness.measured.coupling.moduleValues)
        #expect(built.warnings.isEmpty)
        #expect(built.report.types.count == 92)
        #expect(built.report.crossCheck == .notCompared(.indexAbsent))
    }

    @Test("every nominal type record of the fixture joins one type")
    func nominalJoins() throws {
        let harness = try SyntaxCouplingHarness.coupling()
        let joined = harness.typeJoin()
        let types = harness.collected.types
        let nominal = types.indices.filter { types[$0].kind != .extensionDeclaration }
        let claimed = joined.entries.flatMap(\.records)

        #expect(Set(claimed) == Set(nominal))
        #expect(claimed.count == nominal.count)
        #expect(joined.problems.isEmpty)
    }

    @Test("Probe's two records in sibling scopes are one type, the first its primary, with no warning")
    func probeVariant() throws {
        let harness = try SyntaxCouplingHarness.coupling()
        let joined = harness.typeJoin()
        let probes = joined.entries.filter { entry in
            harness.syntax.modules[entry.module].analysis.types[entry.result].key.path == ["Probe"]
        }
        let entry = try #require(probes.first)
        let lines = entry.records.map { harness.collected.types[$0].range.start.line }
        let types = Self.types("Probe", in: "CouplingCore", of: harness.built().report)

        #expect(probes.count == 1)
        #expect(lines == [23, 28])
        #expect(types.count == 1)
        #expect(types.first?.line == 23)
        #expect(types.first?.localTo == "CouplingCore::Locals::func probe(_: Bool) -> Int")
    }

    @Test("each extension record joins the fact that starts at its first byte")
    func extensionFactsByPosition() throws {
        let harness = try SyntaxCouplingHarness.coupling()
        let joined = harness.typeJoin()
        let types = harness.collected.types
        let extensions = types.indices.filter { types[$0].kind == .extensionDeclaration }
        let offsets = TreeOffsets(harness.inputs.parsedByTarget.flatMap(\.self))

        #expect(Set(joined.factOfRecord.keys) == Set(extensions))
        for (record, fact) in joined.factOfRecord {
            let type = harness.collected.types[record]
            let start = offsets.offset(of: type.range.start, in: type.file)
            #expect(joined.facts[fact].file == type.file)
            #expect(joined.facts[fact].range.lowerBound == start)
            #expect(joined.facts[fact].record == record)
        }
        // The unresolved extension of Ledger.Missing joins its record too.
        #expect(joined.facts.allSatisfy { $0.record != nil })
        #expect(joined.facts.count { $0.holder == nil } == 1)
    }

    @Test("a fact that starts inside its record, not at its first byte, joins the innermost record holding it")
    func extensionFactInsideItsRecord() throws {
        let source = "struct Aa {}\nstruct Bb {}\n\nextension Aa {\n    func one() -> Bb { Bb() }\n}\n\n"
            + "extension Bb {\n    func two() -> Int { 1 }\n}\n"
        var harness = try SyntaxCouplingHarness.single(source)
        let types = harness.syntax.modules[0].analysis.types
        let host = try #require(types.firstIndex { $0.key.path == ["Aa"] })
        let fact = try #require(types[host].extensions.first)
        // A synthetic shape SwiftCodeMetrics never emits: its starts and
        // SwiftStats' agree (§3.3), so only a moved start reaches the
        // innermost fallback. `ByteRange` has no public memberwise init.
        let shifted = try JSONDecoder().decode(
            ByteRange.self,
            from: Data("{\"start\": \(fact.range.start + 1), \"end\": \(fact.range.end)}".utf8)
        )
        harness.editAnalysis(of: "Lib") { $0.types[host].extensions[0].range = shifted }
        let joined = harness.typeJoin()
        let built = harness.built()
        let records = harness.collected.types
        let joinedNames = joined.factOfRecord.keys.sorted().map { records[$0].name }

        #expect(joinedNames == ["Aa", "Bb"])
        #expect(joined.factOfRecord.allSatisfy { record, fact in
            joined.facts[fact].extendedType == records[record].name
        })
        #expect(built.report.typeEdges.map { $0.source.parts[1] + " -> " + $0.target.parts[1] } == ["Aa -> Bb"])
        #expect(built.warnings.isEmpty)
    }

    @Test("String and Swift.String are one group, the four groups each stored once")
    func groups() throws {
        let report = try Self.fixture().report
        let groups = report.types.filter { $0.kindClass == .group }
        let string = try #require(Self.types("String", in: "CouplingCore", of: report).first)

        #expect(groups.map { "\($0.module).\($0.typePath)" } == [
            "CouplingCore.Array", "CouplingCore.String", "CouplingExt.Ledger", "CouplingUI.Array"
        ])
        #expect(groups.allSatisfy { $0.kind == .extensionGroup && $0.typeFile.isEmpty && $0.localTo.isEmpty })
        #expect(string.file == "Sources/CouplingCore/Extensions.swift")
        #expect(string.line == 21)
    }

    @Test("String.Tag and Ledger.Note join by their expected paths, Hidden by its file")
    func expectedPaths() throws {
        let report = try Self.fixture().report
        let tag = try #require(Self.types("String.Tag", in: "CouplingCore", of: report).first)
        let note = try #require(Self.types("Ledger.Note", in: "CouplingExt", of: report).first)
        let hidden = try #require(Self.types("Hidden", in: "CouplingCore", of: report).first)

        #expect(tag.kindClass == .nominal)
        #expect(tag.line == 31)
        #expect(note.file == "Sources/CouplingExt/Ledger+Note.swift")
        #expect(note.typeFile.isEmpty)
        #expect(hidden.typeFile == "Sources/CouplingCore/Extensions.swift")
    }

    @Test("the two local Collectors are two identities, each local to its function's SwiftStats key")
    func collectors() throws {
        let report = try Self.fixture().report
        let collectors = Self.types("Collector", in: "CouplingCore", of: report)

        #expect(collectors.map(\.localTo) == [
            "CouplingCore::Locals::func first() -> Int",
            "CouplingCore::Locals::func second() -> Int"
        ])
        #expect(collectors.map(\.line) == [6, 14])
        #expect(Set(collectors.map(\.identity)).count == 2)
    }

    @Test("every joined record's SwiftCodeMetrics key is SwiftStats' key, but the where-comma member's")
    func keyEquality() throws {
        let harness = try SyntaxCouplingHarness.coupling()
        let functions = harness.functions()
        var differing: [String] = []
        for (index, match) in functions.matches.enumerated() {
            guard let match else {
                continue
            }
            let key = harness.syntax.modules[match.module].analysis.functions[match.record].key
            let mapped = "\(harness.inputs.names.target(of: key.module))::\(key.text)"
                + (key.file.map { " @ \($0)" } ?? "")
            if mapped != functions.records[index].key {
                differing.append(functions.records[index].key)
            }
        }

        #expect(functions.matches.count { $0 != nil } == 102)
        #expect(differing.count == 1)
        #expect(differing.first?.hasPrefix("CouplingCore::Box where Element: Equatable") == true)
    }

    @Test("a position's offset is swift-syntax's after each line break and a byte order mark")
    func treeOffsets() {
        let sources = [
            "let a = 1\nlet b = 2\n", "let a = 1\r\nlet b = 2\r\n", "let a = 1\rlet b = 2\r", "let é = 1\nlet b = 2"
        ]
        for source in sources {
            let tree = Parser.parse(source: source)
            let converter = SourceLocationConverter(fileName: "File.swift", tree: tree)
            let file = ParsedFile(
                path: "File.swift",
                source: source,
                tree: tree,
                hasByteOrderMark: false,
                sha256: ContentHash.sha256(Data(source.utf8))
            )
            let offsets = TreeOffsets([file])
            for (line, column) in [(1, 1), (1, 5), (2, 1), (2, 5)] {
                let expected = converter.position(ofLine: line, column: column).utf8Offset
                #expect(offsets.offset(of: SourcePosition(line: line, column: column), in: "File.swift") == expected)
                #expect(offsets.line(of: expected, in: "File.swift") == line)
            }
        }
        let marked = ParsedFile(
            path: "Bom.swift",
            source: "let a = 1\n",
            tree: Parser.parse(source: "let a = 1\n"),
            hasByteOrderMark: true,
            sha256: ContentHash.sha256(Data("let a = 1\n".utf8))
        )
        let offsets = TreeOffsets([marked])
        #expect(offsets.offset(of: SourcePosition(line: 1, column: 4), in: "Bom.swift") == 0)
        #expect(offsets.offset(of: SourcePosition(line: 2, column: 1), in: "Bom.swift") == 10)
        #expect(offsets.offset(of: SourcePosition(line: 1, column: 1), in: "Other.swift") == nil)
    }
}

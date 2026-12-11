//
//  SyntaxTypeValuesTests.swift
//  SwiftStatsCoreTests
//
//  Each stored type's values, edges and cycles (M7b, design §2.3, §2.4,
//  §9.1, §9.2; step 4), on the Coupling fixture's hand-checked types: each
//  LCOM4 case and null reason, `Dashboard`'s distinct `ce` split and
//  sizes, `ceTotal` as the four classes' sum and the stored out-edges, and
//  `caWithinModule` as the distinct stored in-edge sources, with no edge
//  dropped; the macro flag; the unresolved extension `Ledger.Missing`; and
//  the cycles' numbers, the two 2-cycles of `CouplingCore` ordered by
//  first member, whatever order SwiftCodeMetrics lists them in, and a
//  larger cycle before a smaller one whose first member comes first. A
//  cycle left with one stored member isn't kept.
//

@testable import SwiftStatsCore
import Testing

/// Each stored type's values, edges and cycles.
@Suite("Syntax type values")
struct SyntaxTypeValuesTests {
    /// The fixture type in `module` at `path`.
    private static func type(_ path: String, in module: String = "CouplingCore") throws -> SyntaxTypeValues {
        try #require(SyntaxTypeJoinTests.types(path, in: module, of: try SyntaxTypeJoinTests.fixture().report).first)
    }

    @Test("each LCOM4 value", arguments: [("Split", 2), ("Joined", 1), ("Grid", 1)])
    func lcom4(path: String, lcom4: Int) throws {
        let type = try Self.type(path)

        #expect(type.lcom4 == lcom4)
        #expect(type.lcom4NullReason == nil)
    }

    @Test("each LCOM4 null reason", arguments: [
        ("Detached", SyntaxTypeValues.NullReason.noStateUse),
        ("Stateless", .noStoredProperties),
        ("Lonely", .fewerThanTwoMembers),
        ("Measuring", .notApplicableKind),
        ("Phase", .notApplicableKind)
    ])
    func lcom4Null(path: String, reason: SyntaxTypeValues.NullReason) throws {
        let type = try Self.type(path)

        #expect(type.lcom4 == nil)
        #expect(type.lcom4NullReason == reason)
    }

    @Test("Dashboard: ce 4 concrete, 3 protocol, 2 view, 1 namespace, and its sizes")
    func dashboard() throws {
        let type = try Self.type("Dashboard", in: "CouplingUI")

        #expect([type.ceTotal, type.ceConcrete, type.ceProtocol, type.ceView, type.ceNamespace] == [10, 4, 3, 2, 1])
        #expect(type.ceFamily == 10)
        #expect([type.nom, type.instanceMembers, type.staticMembers] == [11, 7, 4])
        #expect([type.initialisers, type.computedProperties, type.subscripts, type.noa] == [1, 3, 2, 9])
        #expect(type.kind == .structType)
        #expect(type.caseCount == nil)
        #expect(type.isTest == false)
        #expect(type.file == "Sources/CouplingUI/Dashboard.swift")
        #expect(type.line == 28)
    }

    @Test("Phase and Mode count their cases; the test target's types are tests")
    func casesAndTests() throws {
        #expect(try Self.type("Phase").caseCount == 3)
        #expect(try Self.type("Mode").caseCount == 2)
        #expect(try Self.type("Config").caseCount == 0)
        #expect(try Self.type("HelperA", in: "CouplingCoreTests").isTest)
    }

    @Test("ceTotal is the classes' sum and the stored out-edges; caWithinModule the stored in-edge sources")
    func invariants() throws {
        let built = try SyntaxTypeJoinTests.fixture()
        let report = built.report
        for type in report.types {
            let outEdges = report.typeEdges.filter { $0.source == type.identity }
            let sources = Set(report.typeEdges.filter { $0.target == type.identity }.map(\.source))
            #expect(type.ceTotal == type.ceConcrete + type.ceProtocol + type.ceView + type.ceNamespace)
            #expect(type.ceTotal == outEdges.count)
            #expect(type.caWithinModule == sources.count)
        }
        #expect(report.typeEdges.count == 51)
        #expect(built.warnings.allSatisfy { $0.message.contains("type edges in") == false })
    }

    @Test("only Model carries a known attached macro")
    func attachedMacro() throws {
        let report = try SyntaxTypeJoinTests.fixture().report

        #expect(report.types.filter(\.hasKnownAttachedMacro).map(\.typePath) == ["Model"])
    }

    @Test("the unresolved extension of Ledger.Missing, with its target, file and line")
    func unresolvedExtension() throws {
        let report = try SyntaxTypeJoinTests.fixture().report

        #expect(report.unresolvedExtensions == [
            SyntaxUnresolvedExtension(
                module: "CouplingCore",
                extendedType: "Ledger.Missing",
                file: "Sources/CouplingCore/Ledger.swift",
                line: 50
            )
        ])
    }

    @Test("cycles numbered largest first, then by first member, and each member's cycle set")
    func cycles() throws {
        let report = try SyntaxTypeJoinTests.fixture().report
        let members = report.typeCycles.map { cycle in cycle.members.map { "\($0.module).\($0.typePath)" } }

        #expect(report.typeCycles.map(\.number) == [1, 2, 3, 4])
        #expect(members == [
            ["CouplingCore.Lead", "CouplingCore.Middle", "CouplingCore.Trail"],
            ["CouplingCore.Ping", "CouplingCore.Pong"],
            ["CouplingCore.Tick", "CouplingCore.Tock"],
            ["CouplingCoreTests.HelperA", "CouplingCoreTests.HelperB"]
        ])
        for cycle in report.typeCycles {
            for member in cycle.members {
                #expect(report.types.first { $0.identity == member }?.cycle == cycle.number)
            }
        }
        #expect(report.types.count { $0.cycle != nil } == 9)
    }

    @Test("cycle numbers don't follow SwiftCodeMetrics' order: with its cycles reversed, they are the same")
    func cyclesReversed() throws {
        var harness = try SyntaxCouplingHarness.coupling()
        harness.editAnalysis(of: "CouplingCore") { $0.typeCycles.reverse() }
        let report = harness.built().report
        let members = report.typeCycles.map { cycle in cycle.members.map { "\($0.module).\($0.typePath)" } }

        #expect(report.typeCycles.map(\.number) == [1, 2, 3, 4])
        #expect(members == [
            ["CouplingCore.Lead", "CouplingCore.Middle", "CouplingCore.Trail"],
            ["CouplingCore.Ping", "CouplingCore.Pong"],
            ["CouplingCore.Tick", "CouplingCore.Tock"],
            ["CouplingCoreTests.HelperA", "CouplingCoreTests.HelperB"]
        ])
    }

    @Test(
        "a larger cycle is numbered before a smaller one whose first member comes first, in either order",
        arguments: [false, true]
    )
    func largestFirst(reversed: Bool) throws {
        let source = "struct Alpha {\n    let beta: Beta\n}\n\nstruct Beta {\n    let alpha: Alpha\n}\n\n"
            + "struct Xray {\n    let yank: Yank\n}\n\nstruct Yank {\n    let zulu: Zulu\n}\n\n"
            + "struct Zulu {\n    let xray: Xray\n}\n"
        var harness = try SyntaxCouplingHarness.single(source)
        if reversed {
            harness.editAnalysis(of: "Lib") { $0.typeCycles.reverse() }
        }
        let report = harness.built().report

        #expect(report.typeCycles.map(\.number) == [1, 2])
        #expect(report.typeCycles.map { $0.members.map(\.typePath) } == [["Xray", "Yank", "Zulu"], ["Alpha", "Beta"]])
    }

    @Test("a cycle with one stored member isn't kept")
    func cycleOfOne() throws {
        let source = "struct Alpha {\n    let beta: Beta\n}\n\nstruct Beta {\n    let alpha: Alpha\n}\n"
        var harness = try SyntaxCouplingHarness.single(source)
        let whole = harness.built().report
        harness.dropTypes { $0.name == "Beta" }
        let report = harness.built().report

        #expect(whole.typeCycles.map(\.number) == [1])
        #expect(whole.types.map(\.cycle) == [1, 1])
        #expect(report.typeCycles.isEmpty)
        #expect(report.types.map(\.cycle) == [nil])
    }
}

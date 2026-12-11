//
//  FunctionCouplingTests+Mapping.swift
//  SwiftStatsCoreTests
//
//  The coupling mapper's raw values and the cases no fixture reaches (M7b,
//  design §1.5, §2.1–§2.2, §9.2; step 3): every SwiftCodeMetrics status
//  and receiver kind this release has, pinned to what it maps to, the
//  receiver kinds through `ReceiverKind.allCases`; `needs_module_pass` and
//  unknown values, driven as raw strings, with their warnings; the null
//  rules per status; the shared-state lists' order. SwiftCodeMetrics'
//  values have no public initialisers, so they are decoded from JSON. On
//  both fixtures, SwiftCodeMetrics' parameter count, placement mapped,
//  equals SwiftStats' own. A module pass that reordered its records gives
//  no coupling and no status warning, and a property initialiser
//  SwiftCodeMetrics scores is skipped without a warning (the fixture's
//  closure initialiser scores 0, so SwiftCodeMetrics keeps no record of
//  it). This file imports SwiftCodeMetrics, so it spells none of the four
//  names both modules declare.
//

import Foundation
import SwiftCodeMetrics
@testable import SwiftStatsCore
import Testing

extension FunctionCouplingTests {
    /// SwiftCodeMetrics 0.3.0's coupling statuses, as it spells them.
    static let libraryStatuses: [String] = ["computed", "needs_module_pass", "not_applicable_kind"]

    /// Fan-out with distinct counts and two receiver kinds.
    static let fanOutJSON = #"{"byReceiver":{"self":1,"T":2},"calls":[],"distinctBaseNames":2,"fanOut":3,"#
        + #""fanOutChained":0,"fanOutImplicitMember":0,"macroExpansionCount":4}"#

    /// Parameter counts, each kind its own.
    static let parametersJSON = #"{"closureParameterCount":5,"defaultedParameterCount":1,"#
        + #""escapingClosureParameterCount":4,"inoutParameterCount":3,"parameterCount":9,"variadicParameterCount":2}"#

    /// Shared state whose lists are out of order: a precomposed and then a
    /// decomposed "e" with an acute accent, which are canonically equal
    /// (so only the code point tie-break puts the decomposed one first),
    /// and ASCII names.
    static let commonJSON = #"{"globals":["zeta","\#u{E9}","Alpha","e\#u{301}"],"mutableGlobals":["b","a"],"#
        + #""mutableStatics":[],"singletons":["T.shared"],"statics":["T.shared","S.value"]}"#

    /// `json` decoded as `type`.
    static func decoded<Value: Decodable>(_ type: Value.Type, _ json: String) throws -> Value {
        try JSONDecoder().decode(type, from: Data(json.utf8))
    }

    /// The receiver count `kind` maps to; a kind SwiftCodeMetrics adds
    /// fails to compile here.
    static func field(of kind: ReceiverKind) -> KeyPath<CallReceivers, Int> {
        switch kind {
        case .`self`:
            \.onSelf
        case .`super`:
            \.onSuper
        case .chain:
            \.chain
        case .free:
            \.free
        case .implicit:
            \.implicit
        case .implicitMember:
            \.implicitMember
        case .type:
            \.type
        case .unknown:
            \.unknown
        }
    }

    @Test("each SwiftCodeMetrics status maps by its raw value; others are unknown")
    func statusPins() {
        let library: [CouplingStatus] = [.computed, .needsModulePass, .notApplicableKind]

        #expect(library.map(\.rawValue) == Self.libraryStatuses)
        #expect(Self.libraryStatuses.map(FunctionCouplingMapper.status) == [
            .stored(.computed), .needsModulePass, .stored(.notApplicable)
        ])
        #expect(FunctionCouplingMapper.status("computed_later") == .unknown("computed_later"))
        #expect(FunctionCouplingMapper.status("") == .unknown(""))
        #expect(FunctionCoupling.Status.allCases.map(\.rawValue) == ["computed", "notApplicable", "throughAccessors"])
    }

    @Test("each receiver kind maps to its own count, pinned through ReceiverKind.allCases")
    func receiverPins() throws {
        var counts: [String: Int] = [:]
        for (offset, kind) in ReceiverKind.allCases.enumerated() {
            counts[kind.rawValue] = offset + 1
        }
        let mapped = FunctionCouplingMapper.receivers(counts)
        let fanOut = FunctionCouplingMapper.fanOut(try Self.decoded(FanOut.self, Self.fanOutJSON))

        #expect(ReceiverKind.allCases.count == 8)
        #expect(mapped.unknown.isEmpty)
        for (offset, kind) in ReceiverKind.allCases.enumerated() {
            #expect(mapped.receivers[keyPath: Self.field(of: kind)] == offset + 1, "\(kind)")
        }
        #expect(mapped.receivers.total == 36)
        #expect(fanOut.unknown.isEmpty)
        #expect(fanOut.fanOut == FunctionCoupling.FanOut(
            headline: 3,
            implicitMember: 0,
            chained: 0,
            distinctBaseNames: 2,
            macroExpansions: 4,
            byReceiver: CallReceivers(
                onSelf: 1,
                onSuper: 0,
                type: 2,
                free: 0,
                implicit: 0,
                implicitMember: 0,
                chain: 0,
                unknown: 0
            )
        ))
    }

    @Test("a receiver kind no case names is left out of the counts and listed, in code point order")
    func unknownReceivers() {
        let mapped = FunctionCouplingMapper.receivers(["self": 1, "@": 2, "??": 9])

        #expect(mapped.receivers.onSelf == 1)
        #expect(mapped.receivers.total == 1)
        #expect(mapped.unknown == ["??", "@"])
    }

    @Test("fan-out only for a computed record; parameters and shared state whenever given")
    func nullRulesPerStatus() throws {
        let fanOut = try Self.decoded(FanOut.self, Self.fanOutJSON)
        let parameters = try Self.decoded(ParameterCounts.self, Self.parametersJSON)
        let common = try Self.decoded(CommonCoupling.self, Self.commonJSON)
        let mappedFanOut = FunctionCouplingMapper.fanOut(fanOut).fanOut
        let mappedParameters = ParameterKinds(
            defaulted: 1,
            variadic: 2,
            inOut: 3,
            closure: 5,
            escapingClosure: 4
        )
        let mappedCommon = FunctionCouplingMapper.common(common)
        let map = { (status: String) in
            FunctionCouplingMapper.map(status: status, fanOut: fanOut, parameters: parameters, common: common)
        }

        #expect(FunctionCouplingMapper.parameters(parameters) == mappedParameters)
        let computed = FunctionCoupling(
            status: .computed,
            fanOut: mappedFanOut,
            parameters: mappedParameters,
            common: mappedCommon
        )
        #expect(map("computed") == .coupling(computed, unknownReceivers: []))
        #expect(map("not_applicable_kind") == .coupling(
            FunctionCoupling(status: .notApplicable, fanOut: nil, parameters: mappedParameters, common: mappedCommon),
            unknownReceivers: []
        ))
        #expect(map("needs_module_pass") == .needsModulePass)
        #expect(map("later") == .unknownStatus("later"))
        #expect(FunctionCouplingMapper.map(status: "computed", fanOut: nil, parameters: nil, common: nil) == .coupling(
            FunctionCoupling(status: .computed, fanOut: nil, parameters: nil, common: nil),
            unknownReceivers: []
        ))
    }

    @Test("the shared-state lists are sorted by NFC bytes, code points breaking a tie")
    func commonSorted() throws {
        let common = FunctionCouplingMapper.common(try Self.decoded(CommonCoupling.self, Self.commonJSON))
        let scalars = common.globals.map { $0.unicodeScalars.map(\.value) }

        // Canonically equal names compare equal as Strings, so compare scalars.
        let expected: [[UInt32]] = [
            "Alpha".unicodeScalars.map(\.value), "zeta".unicodeScalars.map(\.value), [0x65, 0x301], [0xE9]
        ]
        #expect(scalars == expected)
        #expect(common.mutableGlobals == ["a", "b"])
        #expect(common.statics == ["S.value", "T.shared"])
        #expect(common.singletons == ["T.shared"])
        #expect(common.mutableStatics.isEmpty)
    }

    @Test("needs_module_pass, an unknown status and an unknown receiver kind warn in these words")
    func warningTexts() {
        let values = FunctionCoupling(status: .computed, fanOut: nil, parameters: nil, common: nil)
        let problems = [
            FunctionCouplingMapper.Problem(file: "b.swift", line: 1, message: "a"),
            FunctionCouplingMapper.Problem(file: "a.swift", line: 9, message: "b"),
            FunctionCouplingMapper.Problem(file: "a.swift", line: 2, message: "z"),
            FunctionCouplingMapper.Problem(file: "a.swift", line: 2, message: "c")
        ]

        #expect(FunctionCouplingMapper.messages(of: .needsModulePass, key: "Lib::func f()") == [
            "SwiftCodeMetrics left Lib::func f() at needs_module_pass after the module pass"
        ])
        #expect(FunctionCouplingMapper.messages(of: .unknownStatus("later"), key: "Lib::func f()") == [
            #"unknown SwiftCodeMetrics coupling status "later""#
        ])
        #expect(FunctionCouplingMapper.messages(of: .coupling(values, unknownReceivers: ["??", "@"]), key: "k") == [
            #"unknown SwiftCodeMetrics receiver kind "??""#, #"unknown SwiftCodeMetrics receiver kind "@""#
        ])
        #expect(FunctionCouplingMapper.messages(of: .coupling(values, unknownReceivers: []), key: "k").isEmpty)
        #expect(problems.sorted(by: FunctionCouplingMapper.Problem.precedes).map(\.message) == ["c", "z", "b", "a"])
        // Canonically equal file names: code point order puts the
        // decomposed one (U+0065 U+0301) first, before the messages count.
        let equalFiles = [
            FunctionCouplingMapper.Problem(file: "\u{E9}.swift", line: 1, message: "a"),
            FunctionCouplingMapper.Problem(file: "e\u{301}.swift", line: 1, message: "b")
        ]
        #expect(equalFiles.sorted(by: FunctionCouplingMapper.Problem.precedes).map(\.message) == ["b", "a"])
    }

    @Test("SwiftCodeMetrics' parameter count, placement mapped, equals SwiftStats' own", arguments: fixtures)
    func parameterCountsAgree(fixture: String) throws {
        let inputs = fixture == "Coupling" ? try SyntaxWalkHarness.coupling() : try SyntaxWalkHarness.allKinds()
        let measured = inputs.measured(table: SyntaxWalkHarness.fixtureTable)
        let syntax = inputs.walk(.parallel, table: SyntaxWalkHarness.fixtureTable)
        let joined = SyntaxRecordJoin.join(measured.records, syntax: syntax, files: measured.parsed)
        let library = { (index: Int) -> Int? in
            joined.matches[index].flatMap { match in
                syntax.modules[match.module].analysis.functions[match.record].parameters?.parameterCount
            }
        }
        var compared = 0
        for (index, record) in joined.records.enumerated() where record.coupling?.parameters != nil {
            var count = library(index)
            if record.coupling?.status == .placed {
                let accessors = joined.records.indices.filter { place in
                    joined.records[place].kind == .accessor && joined.records[place].parentKey == record.key
                }
                count = accessors.lazy.compactMap(library).first
            }
            #expect(count == record.parameterCount, "\(record.key)")
            compared += 1
        }

        #expect(joined.records == measured.records)
        #expect(compared == measured.records.filter { $0.coupling?.parameters != nil }.count)
        #expect(compared > 0)
    }

    @Test("a module pass that reordered its records gives them no coupling and no status warning")
    func reorderedModule() throws {
        let inputs = try SyntaxWalkHarness.coupling()
        let measured = inputs.measured(table: SyntaxWalkHarness.fixtureTable)
        let syntax = inputs.walk(.parallel, table: SyntaxWalkHarness.fixtureTable)
        let index = try #require(syntax.modules.firstIndex { $0.module == "CouplingCore" })
        let target = try #require(inputs.targets.first { $0.name == "CouplingCore" })
        let options = SyntaxWalk.options(ignoresCaseStatements: false)
        let trees = Dictionary(uniqueKeysWithValues: measured.parsed.map { ($0.file.path, $0.file.tree) })
        let filePasses = try syntax.modules[index].files.map { file in
            SwiftCodeMetrics.analyzeFile(
                SourceFileInput(path: file.path, tree: try #require(trees[file.path])),
                module: "CouplingCore",
                options: options
            )
        }
        var reordered = syntax.modules[index].analysis
        reordered.functions.reverse()
        var modules = syntax.modules
        modules[index] = SyntaxWalk.moduleSyntax(
            target: target,
            c99: "CouplingCore",
            filePasses: filePasses,
            analysis: reordered
        )
        let fallen = PackageSyntax(modules: modules, package: syntax.package, warnings: [])
        let unscored = measured.records.map { record in
            var copy = record
            copy.complexity = nil
            copy.coupling = nil
            return copy
        }
        let joined = SyntaxRecordJoin.join(unscored, syntax: fallen, files: measured.parsed)
        let core = joined.records.filter { $0.module == "CouplingCore" }
        let others = joined.records.filter { $0.module != "CouplingCore" && $0.complexity != nil }

        #expect(modules[index].hasCoupling == false)
        #expect(core.contains { $0.complexity != nil })
        #expect(core.allSatisfy { $0.coupling == nil })
        #expect(others.isEmpty == false)
        #expect(others.allSatisfy { $0.coupling != nil })
        #expect(joined.warnings.isEmpty)
    }

    @Test("a property initialiser SwiftCodeMetrics scores joins no record, gives no warning and no values")
    func propertyInitializerSkipped() {
        let source = """
        struct Panel {
            let render: () -> Int = { Bool.random() ? 1 : 2 }
            func pick() -> Int { 1 }
        }

        """
        let inputs = SyntaxWalkHarness.single(source)
        let syntax = inputs.walk(.parallel, table: SyntaxWalkHarness.fixtureTable)
        let files = inputs.parsedByTarget[0].map { (module: "Lib", file: $0) }
        let joined = SyntaxRecordJoin.join(CollectorHarness.collect(source), syntax: syntax, files: files)
        let kinds = syntax.modules.flatMap(\.analysis.functions).map(\.kind.rawValue)

        #expect(kinds.contains("property_initializer"))
        #expect(joined.records.map(\.name) == ["pick"])
        #expect(joined.records.allSatisfy { $0.coupling?.status == .computed })
        #expect(joined.warnings.isEmpty)
    }
}

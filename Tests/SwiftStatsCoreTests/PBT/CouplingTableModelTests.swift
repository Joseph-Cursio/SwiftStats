//
//  CouplingTableModelTests.swift
//  SwiftStatsCoreTests
//
//  `CouplingTableModel` on inputs worked by hand from the table of the M7b
//  design's section 2.1: every row, each with a number of its own so that
//  two columns taken for each other show, and the cases where two readings
//  of a "null when" differ. Its author had not read the product's mapper.
//  SwiftCodeMetrics' values have no public initialiser but the decoding
//  one, so each is decoded with nothing in it and then filled.
//

import Foundation
import SwiftCodeMetrics
@testable import SwiftStatsCore
import Testing

/// The table's reference on inputs worked by hand.
@Suite("Coupling table model")
struct CouplingTableModelTests {
    /// A function's key, as the messages name it.
    private static let key = "App/run()"
    /// SwiftStats' columns for `rawFanOut()`.
    private static let fanOut = FunctionCoupling.FanOut(
        headline: 23,
        implicitMember: 6,
        chained: 7,
        distinctBaseNames: 19,
        macroExpansions: 9,
        byReceiver: CallReceivers(
            onSelf: 1,
            onSuper: 2,
            type: 3,
            free: 4,
            implicit: 5,
            implicitMember: 6,
            chain: 7,
            unknown: 8
        )
    )
    /// SwiftStats' columns for `rawParameters()`, which leave out its 16.
    private static let parameters = ParameterKinds(
        defaulted: 11,
        variadic: 12,
        inOut: 13,
        closure: 15,
        escapingClosure: 14
    )
    /// SwiftStats' lists for `rawCommon()`.
    private static let common = FunctionCoupling.Common(
        globals: ["count", "limit"],
        mutableGlobals: ["count", "total"],
        statics: ["One.alpha", "Two.shared"],
        mutableStatics: ["One.beta", "Two.beta"],
        singletons: ["Two.shared", "Vendor.main"]
    )

    /// The value `json` decodes to.
    private static func decoded<Value: Decodable>(_ json: String) throws -> Value {
        try JSONDecoder().decode(Value.self, from: Data(json.utf8))
    }

    /// SwiftCodeMetrics' fan-out. The kinds' 36 are the headline's 23 and
    /// the 6 and 7 counted apart.
    private static func rawFanOut() throws -> FanOut {
        var raw: FanOut = try decoded(
            """
            {"fanOut": 0, "fanOutImplicitMember": 0, "fanOutChained": 0, "byReceiver": {},
            "distinctBaseNames": 0, "macroExpansionCount": 0, "calls": []}
            """
        )
        raw.fanOut = 23
        raw.fanOutImplicitMember = 6
        raw.fanOutChained = 7
        raw.distinctBaseNames = 19
        raw.macroExpansionCount = 9
        for (place, name) in CouplingTableModel.receiverKinds.enumerated() {
            if let kind = ReceiverKind(rawValue: name) {
                raw.byReceiver[kind] = place + 1
            }
        }
        return raw
    }

    /// SwiftCodeMetrics' parameter counts, every number its own.
    private static func rawParameters() throws -> ParameterCounts {
        var raw: ParameterCounts = try decoded(
            """
            {"parameterCount": 0, "defaultedParameterCount": 0, "variadicParameterCount": 0,
            "inoutParameterCount": 0, "closureParameterCount": 0, "escapingClosureParameterCount": 0}
            """
        )
        raw.parameterCount = 16
        raw.defaultedParameterCount = 11
        raw.variadicParameterCount = 12
        raw.inoutParameterCount = 13
        raw.closureParameterCount = 15
        raw.escapingClosureParameterCount = 14
        return raw
    }

    /// SwiftCodeMetrics' lists, every name its own and none in order.
    private static func rawCommon() throws -> CommonCoupling {
        var raw: CommonCoupling = try decoded(
            """
            {"globals": [], "mutableGlobals": [], "statics": [], "mutableStatics": [], "singletons": []}
            """
        )
        raw.globals = ["limit", "count"]
        raw.mutableGlobals = ["total", "count"]
        raw.statics = ["Two.shared", "One.alpha"]
        raw.mutableStatics = ["Two.beta", "One.beta"]
        raw.singletons = ["Vendor.main", "Two.shared"]
        return raw
    }

    /// The outcome of `status` with all three values given.
    private static func outcome(_ status: String) throws -> CouplingTableModel.Outcome {
        CouplingTableModel.outcome(
            status: status,
            fanOut: try rawFanOut(),
            parameters: try rawParameters(),
            common: try rawCommon(),
            key: key
        )
    }

    @Test("A computed record fills every column from its own value")
    func computedFillsEveryColumn() throws {
        let found = try Self.outcome("computed")
        let wanted = FunctionCoupling(
            status: .computed,
            fanOut: Self.fanOut,
            parameters: Self.parameters,
            common: Self.common
        )
        #expect(CouplingTableModel.isSame(found.coupling, wanted))
        #expect(found.messages.isEmpty)
    }

    @Test("A computed record's nil values stay nil")
    func computedKeepsNil() {
        let found = CouplingTableModel.outcome(
            status: "computed",
            fanOut: nil,
            parameters: nil,
            common: nil,
            key: Self.key
        )
        let wanted = FunctionCoupling(status: .computed, fanOut: nil, parameters: nil, common: nil)
        #expect(CouplingTableModel.isSame(found.coupling, wanted))
        #expect(found.messages.isEmpty)
    }

    @Test("A not-applicable record loses its fan-out and keeps the rest")
    func notApplicableLosesFanOutAlone() throws {
        let found = try Self.outcome("not_applicable_kind")
        let wanted = FunctionCoupling(
            status: .notApplicable,
            fanOut: nil,
            parameters: Self.parameters,
            common: Self.common
        )
        #expect(CouplingTableModel.isSame(found.coupling, wanted))
        #expect(found.messages.isEmpty)
    }

    @Test("A record left at needs_module_pass gives its message and no coupling")
    func needsModulePassGivesNoCoupling() throws {
        let found = try Self.outcome("needs_module_pass")
        #expect(found.coupling == nil)
        #expect(found.messages == ["SwiftCodeMetrics left App/run() at needs_module_pass after the module pass"])
    }

    @Test("Any other status is unknown, SwiftStats' own words for one too", arguments: [
        "", "Computed", "computed ", "notApplicable", "throughAccessors"
    ])
    func otherStatusIsUnknown(status: String) throws {
        let found = try Self.outcome(status)
        #expect(found.coupling == nil)
        #expect(found.messages == ["unknown SwiftCodeMetrics coupling status \"\(status)\""])
    }

    @Test("Each raw receiver kind has the column the table gives it", arguments: [
        ("self", [1, 0, 0, 0, 0, 0, 0, 0]),
        ("super", [0, 1, 0, 0, 0, 0, 0, 0]),
        ("T", [0, 0, 1, 0, 0, 0, 0, 0]),
        ("free", [0, 0, 0, 1, 0, 0, 0, 0]),
        ("implicit", [0, 0, 0, 0, 1, 0, 0, 0]),
        (".", [0, 0, 0, 0, 0, 1, 0, 0]),
        ("chain", [0, 0, 0, 0, 0, 0, 1, 0]),
        ("?", [0, 0, 0, 0, 0, 0, 0, 1])
    ])
    func receiverKindHasItsColumn(kind: String, wanted: [Int]) {
        let found = CouplingTableModel.receivers([kind: 1])
        let columns = found.columns
        #expect([
            columns.onSelf, columns.onSuper, columns.type, columns.free,
            columns.implicit, columns.implicitMember, columns.chain, columns.unknown
        ] == wanted)
        #expect(found.messages.isEmpty)
    }

    @Test("The table's raw receiver kinds are the ones SwiftCodeMetrics has")
    func receiverKindsAreAllThere() {
        #expect(Set(CouplingTableModel.receiverKinds) == Set(ReceiverKind.allCases.map(\.rawValue)))
    }

    @Test("Unknown receiver kinds are in no column and are told in code point order, a 0 too")
    func unknownReceiversAreTold() {
        let found = CouplingTableModel.receivers(["type": 1, "self": 1, "Z": 0, "": 1, "\u{E9}": 1, "a": 1])
        let wanted = CallReceivers(
            onSelf: 1,
            onSuper: 0,
            type: 0,
            free: 0,
            implicit: 0,
            implicitMember: 0,
            chain: 0,
            unknown: 0
        )
        #expect(found.columns == wanted)
        let told = ["", "Z", "a", "type", "\u{E9}"].map { "unknown SwiftCodeMetrics receiver kind \"\($0)\"" }
        #expect(found.messages == told)
    }

    @Test("Names are in their normal form's order, then their own scalars'")
    func namesAreInNormalFormOrder() {
        // "e" and a combining acute is U+00E9 in form C, after "z"; by its
        // own scalars it would come before "f".
        let names = ["\u{E9}", "e\u{301}", "z", "f"]
        let found = CouplingTableModel.sorted(names)
        let wanted = ["f", "z", "e\u{301}", "\u{E9}"]
        #expect(CouplingTableModel.isSame(found, wanted))
        #expect(CouplingTableModel.isSame(CouplingTableModel.sorted(names.reversed()), wanted))
    }

    @Test("Two canonically equal names aren't the same to a comparison")
    func comparisonIsByScalars() {
        func coupling(_ name: String) -> FunctionCoupling {
            let lists = FunctionCoupling.Common(
                globals: [],
                mutableGlobals: [],
                statics: [name],
                mutableStatics: [],
                singletons: []
            )
            return FunctionCoupling(status: .computed, fanOut: nil, parameters: nil, common: lists)
        }
        #expect(CouplingTableModel.isSame(coupling("\u{E9}"), coupling("\u{E9}")))
        #expect(CouplingTableModel.isSame(coupling("\u{E9}"), coupling("e\u{301}")) == false)
        #expect(CouplingTableModel.isSame(coupling("name"), nil) == false)
        #expect(CouplingTableModel.isSame(["\u{E9}"], ["e\u{301}"]) == false)
    }
}

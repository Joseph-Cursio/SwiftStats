//
//  FunctionCouplingTests.swift
//  SwiftStatsCoreTests
//
//  Each record's coupling values (M7b, design §2.1–§2.2, §9.2; step 3), on
//  the Coupling fixture's hand-checked records, whose counts are distinct
//  wherever a swapped mapping could hide (design §9.1 and its erratum E1):
//  `Receivers.calls` with receiver kinds 1 to 8, `Parameters.configure`
//  with parameter kinds 1, 2, 3, 5 and 4, `SharedState.touch` with lists of
//  3, 2, 10, 4 and 5 names, and `Grid`'s two subscripts, one placed through
//  its accessors. On both fixtures: the receiver counts sum to the three
//  fan-out counts, and the null rules hold per status and kind. Also the
//  JSON's shape and `replacingKeys`. The mapper's raw values, the
//  parameter counts against SwiftStats' own, and the cases no fixture
//  reaches are in `FunctionCouplingTests+Mapping.swift`, and those driven
//  through the join in `FunctionCouplingTests+Attach.swift`.
//

import Foundation
@testable import SwiftStatsCore
import Testing

/// Each record's coupling values.
@Suite("Function coupling")
struct FunctionCouplingTests {
    /// The two fixtures the rules are checked on.
    static let fixtures: [String] = ["AllKinds", "Coupling"]

    /// No parameter kinds of any count.
    static let noParameters = ParameterKinds(
        defaulted: 0,
        variadic: 0,
        inOut: 0,
        closure: 0,
        escapingClosure: 0
    )

    /// Shared state of no kind.
    static let noCommon = FunctionCoupling.Common(
        globals: [],
        mutableGlobals: [],
        statics: [],
        mutableStatics: [],
        singletons: []
    )

    /// `fixture`'s measured records, as a scan measures them with the
    /// fixture's platform table.
    static func measured(_ fixture: String) throws -> ScanMeasurements {
        let inputs = fixture == "Coupling" ? try SyntaxWalkHarness.coupling() : try SyntaxWalkHarness.allKinds()
        return inputs.measured(table: SyntaxWalkHarness.fixtureTable)
    }

    /// The Coupling fixture's records in `CouplingCore`'s `file` whose
    /// name is `name`, in record order.
    private static func records(_ name: String, in file: String) throws -> [FunctionRecord] {
        try measured("Coupling").records.filter { $0.file == "Sources/CouplingCore/\(file)" && $0.name == name }
    }

    @Test("Receivers.calls: each receiver kind its own count, and fan-out worked out from Spec §8.1")
    func receivers() throws {
        let record = try #require(try Self.records("calls", in: "Receivers.swift").first)
        // self: assemble(); super: prepare, finish; type: Counter(),
        // Counter.make, Meter.read; free: freeOne-Three and tally; implicit:
        // baseOne-Five (another module's, which no table here resolves);
        // implicit member: .one-.six; chain: chainOne-Seven on assemble()'s
        // result; unknown: item.partOne-Seven and item.tally.
        let byReceiver = CallReceivers(
            onSelf: 1,
            onSuper: 2,
            type: 3,
            free: 4,
            implicit: 5,
            implicitMember: 6,
            chain: 7,
            unknown: 8
        )
        // The headline leaves out the implicit-member and chained keys:
        // 36 - 6 - 7 = 23. Its base names: the free tally() and
        // item.tally() share one, so 22. One #fileID.
        let fanOut = FunctionCoupling.FanOut(
            headline: 23,
            implicitMember: 6,
            chained: 7,
            distinctBaseNames: 22,
            macroExpansions: 1,
            byReceiver: byReceiver
        )

        #expect(record.coupling == FunctionCoupling(
            status: .computed,
            fanOut: fanOut,
            parameters: Self.noParameters,
            common: Self.noCommon
        ))
        #expect(record.parameterCount == 1)
    }

    @Test("Parameters.configure: defaulted 1, variadic 2, inout 3, closure 5 of which escaping 4")
    func parameters() throws {
        let record = try #require(try Self.records("configure", in: "Parameters.swift").first)
        let parameters = ParameterKinds(defaulted: 1, variadic: 2, inOut: 3, closure: 5, escapingClosure: 4)
        // Its one call, flag.toggle(), has an unknown receiver.
        let receivers = CallReceivers(
            onSelf: 0,
            onSuper: 0,
            type: 0,
            free: 0,
            implicit: 0,
            implicitMember: 0,
            chain: 0,
            unknown: 1
        )
        let fanOut = FunctionCoupling.FanOut(
            headline: 1,
            implicitMember: 0,
            chained: 0,
            distinctBaseNames: 1,
            macroExpansions: 0,
            byReceiver: receivers
        )

        #expect(record.coupling == FunctionCoupling(
            status: .computed,
            fanOut: fanOut,
            parameters: parameters,
            common: Self.noCommon
        ))
        #expect(record.parameterCount == 11)
    }

    @Test("SharedState.touch: lists of 3, 2, 10, 4 and 5 names, each sorted")
    func sharedState() throws {
        let record = try #require(try Self.records("touch", in: "SharedState.swift").first)
        let common = try #require(record.coupling?.common)
        let statics = [
            "Beacon.shared", "Config.alpha", "Config.beta", "Config.delta", "Config.epsilon",
            "Config.eta", "Config.gamma", "Config.zeta", "Journal.shared", "Vault.shared"
        ]

        #expect(record.coupling?.status == .computed)
        #expect(common.globals == ["counterOne", "counterTwo", "fixedLimit"])
        #expect(common.mutableGlobals == ["counterOne", "counterTwo"])
        #expect(common.statics == statics)
        #expect(common.mutableStatics == ["Config.delta", "Config.epsilon", "Config.eta", "Config.zeta"])
        #expect(common.singletons == [
            "Beacon.shared", "FileManager.default", "Journal.shared", "UserDefaults.standard", "Vault.shared"
        ])
        let counts = [
            common.globalRefs, common.mutableGlobalRefs, common.staticRefs, common.mutableStaticRefs,
            common.singletonRefs
        ]
        #expect(counts == [3, 2, 10, 4, 5])
    }

    @Test("a subscript with explicit accessors takes its parameters through them; a shorthand one has its own")
    func subscriptPlacement() throws {
        let measured = try Self.measured("Coupling")
        let grid = measured.records.filter { $0.file == "Sources/CouplingCore/Subscripts.swift" }
        let subscripts = grid.filter { $0.kind == .subscriptDeclaration }
        try #require(subscripts.count == 2)
        let (explicit, shorthand) = (subscripts[0], subscripts[1])
        let accessors = grid.filter { $0.kind == .accessor && $0.parentKey == explicit.key }

        #expect(explicit.parameterCount == 1)
        #expect(explicit.complexity == nil)
        #expect(explicit.coupling == FunctionCoupling(
            status: .placed,
            fanOut: nil,
            parameters: Self.noParameters,
            common: nil
        ))
        #expect(accessors.map(\.accessorKind) == ["get", "set"])
        for accessor in accessors {
            #expect(accessor.coupling?.status == .computed)
            #expect(accessor.coupling?.parameters == nil)
            #expect(accessor.coupling?.fanOut != nil)
            #expect(accessor.coupling?.common == Self.noCommon)
        }
        #expect(shorthand.parameterCount == 2)
        #expect(shorthand.coupling?.status == .computed)
        #expect(shorthand.coupling?.parameters == Self.noParameters)
        #expect(shorthand.coupling?.fanOut != nil)
        #expect(measured.warnings.isEmpty)
    }

    @Test("every computed record's receiver counts sum to its three fan-out counts", arguments: fixtures)
    func receiversSumToFanOut(fixture: String) throws {
        let computed = try Self.measured(fixture).records.compactMap { record in
            record.coupling?.status == .computed ? record.coupling : nil
        }

        #expect(computed.isEmpty == false)
        for coupling in computed {
            let fanOut = try #require(coupling.fanOut)
            #expect(fanOut.byReceiver.total == fanOut.headline + fanOut.implicitMember + fanOut.chained)
            #expect(fanOut.distinctBaseNames <= fanOut.headline)
        }
    }

    @Test("values are null by status and kind, never 0", arguments: fixtures)
    func nullRules(fixture: String) throws {
        let measured = try Self.measured(fixture)
        let placed = measured.records.filter { $0.coupling?.status == .placed }

        #expect(measured.warnings.isEmpty)
        for record in measured.records {
            let coupling = record.coupling
            // Every scored record joined a module-pass record, so has values.
            #expect((record.complexity != nil) == (coupling != nil && coupling?.status != .placed))
            #expect(coupling?.status != .notApplicable)
            #expect((coupling?.status == .computed) == (coupling?.fanOut != nil), "\(record.key)")
            #expect(coupling?.status == .computed || coupling?.common == nil, "\(record.key)")
            switch record.kind {
            case .accessor, .deinitializer, .topLevelCode:
                #expect(coupling?.parameters == nil, "\(record.key)")
            case .function, .initializer, .subscriptDeclaration:
                #expect((coupling?.parameters != nil) == (record.parameterCount != nil), "\(record.key)")
            }
        }
        #expect(placed.allSatisfy { $0.kind == .subscriptDeclaration && $0.complexity == nil })
        #expect(placed.allSatisfy { $0.coupling?.fanOut == nil && $0.coupling?.parameters != nil })
    }

    @Test("a record copied with new keys keeps its coupling")
    func replacingKeysKeepsCoupling() throws {
        let record = try #require(try Self.records("calls", in: "Receivers.swift").first)
        let copy = record.replacingKeys(key: "CouplingCore::Receivers::func renamed()", parentKey: "parent")

        #expect(record.coupling != nil)
        #expect(copy.coupling == record.coupling)
        #expect(copy.key == "CouplingCore::Receivers::func renamed()")
    }

    @Test("the JSON names the receiver and parameter kinds as design §2.1 does, and leaves null groups out")
    func jsonShape() throws {
        let receivers = CallReceivers(
            onSelf: 1,
            onSuper: 2,
            type: 3,
            free: 4,
            implicit: 5,
            implicitMember: 6,
            chain: 7,
            unknown: 8
        )
        let full = FunctionCoupling(
            status: .computed,
            fanOut: FunctionCoupling.FanOut(
                headline: 9,
                implicitMember: 10,
                chained: 11,
                distinctBaseNames: 12,
                macroExpansions: 13,
                byReceiver: receivers
            ),
            parameters: ParameterKinds(
                defaulted: 1,
                variadic: 2,
                inOut: 3,
                closure: 4,
                escapingClosure: 5
            ),
            common: FunctionCoupling.Common(
                globals: ["g"],
                mutableGlobals: ["m"],
                statics: ["s"],
                mutableStatics: ["t"],
                singletons: ["u"]
            )
        )
        let placed = FunctionCoupling(status: .placed, fanOut: nil, parameters: Self.noParameters, common: nil)
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        let fullText = try #require(String(bytes: try encoder.encode(full), encoding: .utf8))
        let placedText = try #require(String(bytes: try encoder.encode(placed), encoding: .utf8))

        #expect(fullText == #"{"common":{"globals":["g"],"mutableGlobals":["m"],"mutableStatics":["t"],"#
            + #""singletons":["u"],"statics":["s"]},"fanOut":{"byReceiver":{"chain":7,"free":4,"implicit":5,"#
            + #""implicitMember":6,"self":1,"super":2,"type":3,"unknown":8},"chained":11,"distinctBaseNames":12,"#
            + #""headline":9,"implicitMember":10,"macroExpansions":13},"parameters":{"closure":4,"defaulted":1,"#
            + #""escapingClosure":5,"inout":3,"variadic":2},"status":"computed"}"#)
        #expect(placedText == #"{"parameters":{"closure":0,"defaulted":0,"escapingClosure":0,"inout":0,"#
            + #""variadic":0},"status":"throughAccessors"}"#)
        #expect(try JSONDecoder().decode(FunctionCoupling.self, from: Data(fullText.utf8)) == full)
    }
}

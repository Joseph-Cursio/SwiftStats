//
//  FunctionCouplingMapperPBT+BodyExamples.swift
//  SwiftStatsCoreTests
//
//  Named examples of function coupling over a drafted file (M7b, design
//  §2.1, §2.2, §3.1), each calling the property's check with numbers
//  worked by hand beside it, and a meta-test that feeds planted defects'
//  records to that check.
//

@testable import SwiftStatsCore
import Testing

extension FunctionCouplingMapperPBT {
    /// The file of `subscriptThroughFirstAccessor`: a subscript with a
    /// defaulted parameter and an escaping closure, its `set` before its
    /// `get`.
    static let subscriptDraft = bodyDraft(FunctionBodyDraft.Member(
        form: .accessorSubscript,
        parameters: [FunctionBodyGen.parameterTexts[1]] + FunctionBodyGen.parameterTexts
            .filter { $0.parameter.type == .escaping(.function) },
        accessors: ["set", "get"],
        isOnOneLine: false,
        bodies: [FunctionBodyGen.selfCalls, FunctionBodyGen.chainedCalls]
    ))

    /// A drafted file of one member and nothing around `Host`.
    static func bodyDraft(_ member: FunctionBodyDraft.Member) -> FunctionBodyDraft {
        FunctionBodyDraft(
            opening: .scaffold,
            members: [member],
            hasInitialValue: false,
            hasMacroFunction: false,
            decoy: 0
        )
    }

    /// `draft` as a scan measures it.
    static func measuredFile(_ draft: FunctionBodyDraft) throws -> MeasuredFile {
        let measured = try SyntaxCouplingPBT.measuredAlone(draft.bytes, path: bodyPath).measured
        return MeasuredFile(measured, draft: draft)
    }

    /// `coupling` with its chained keys counted in its headline.
    static func countingChained(_ coupling: FunctionCoupling?) -> FunctionCoupling? {
        coupling.map { given in
            FunctionCoupling(
                status: given.status,
                fanOut: given.fanOut.map { fanOut in
                    FunctionCoupling.FanOut(
                        headline: fanOut.headline + fanOut.chained,
                        implicitMember: fanOut.implicitMember,
                        chained: fanOut.chained,
                        distinctBaseNames: fanOut.distinctBaseNames,
                        macroExpansions: fanOut.macroExpansions,
                        byReceiver: fanOut.byReceiver
                    )
                },
                parameters: given.parameters,
                common: given.common
            )
        }
    }

    @Test("chained and implicit-member calls are counted apart from the headline, a chain's first call in it")
    func chainedAndImplicitCountApart() throws {
        let draft = Self.bodyDraft(FunctionBodyDraft.Member(
            form: .function,
            parameters: [],
            accessors: [],
            isOnOneLine: false,
            bodies: [FunctionBodyGen.chainedCalls + FunctionBodyGen.implicitMemberCalls + FunctionBodyGen.superCalls]
        ))
        let file = try Self.measuredFile(draft)
        let fanOut = file.records.first?.coupling?.fanOut

        #expect(Self.checkBodies(file, draft.rendered))
        // freeA() once, and upA(), upB() and tally() on super.
        #expect(fanOut?.headline == 4)
        #expect(fanOut?.chained == 3)
        #expect(fanOut?.implicitMember == 3)
        #expect(fanOut?.distinctBaseNames == 4)
    }

    @Test("a subscript takes its parameter kinds through its first accessor, which keeps none of them")
    func subscriptThroughFirstAccessor() throws {
        let file = try Self.measuredFile(Self.subscriptDraft)

        #expect(Self.checkBodies(file, Self.subscriptDraft.rendered))
        #expect(file.records.map(\.coupling?.status) == [.placed, .computed, .computed])
        #expect(file.records.map(\.coupling?.parameters) == [
            ParameterKinds(defaulted: 1, variadic: 0, inOut: 0, closure: 1, escapingClosure: 1), nil, nil
        ])
    }

    @Test("on line 1 after a byte order mark, two accessors on one line each join their own record")
    func markedAccessorsOnOneLine() throws {
        let source = "struct Grid { subscript(key: Int = 1) -> Int { get { outA() } set { outB(); outC() } } }\n"
        let bodies = [
            Array(FunctionBodyGen.implicitCalls.prefix(1)),
            Array(FunctionBodyGen.implicitCalls.dropFirst().prefix(2))
        ]
        let accessors = zip(["get", "set"], bodies).map { accessor, body in
            FunctionBodyDraft.Drafted(
                kind: .accessor,
                name: "subscript",
                accessorKind: accessor,
                body: body.flatMap(\.statements),
                parameters: .absent,
                isPlaced: false
            )
        }
        let subscripted = FunctionBodyDraft.Drafted(
            kind: .subscriptDeclaration,
            name: "subscript",
            accessorKind: nil,
            body: [],
            parameters: .listed([FunctionBodyGen.parameterTexts[1].parameter]),
            isPlaced: true
        )
        let measured = try SyntaxCouplingPBT.measuredAlone(
            FunctionBodyDraft.byteOrderMark + Array(source.utf8),
            path: Self.bodyPath
        )
        .measured
        let file = MeasuredFile(records: measured.records, warnings: measured.warnings)

        #expect(Self.checkBodies(file, FunctionBodyDraft.Rendered(
            text: source,
            firstMemberLine: 1,
            drafted: [subscripted] + accessors,
            macroLine: nil
        )))
        #expect(file.records.map(\.coupling?.fanOut?.headline) == [nil, 1, 2])
    }

    @Test("a planted defect's records fail couplingFollowsTheDraft's laws")
    func bodyDefectsDetected() throws {
        let rendered = Self.subscriptDraft.rendered
        let file = try Self.measuredFile(Self.subscriptDraft)
        let edited = { (change: (FunctionRecord) -> FunctionCoupling?) in
            MeasuredFile(
                records: file.records.map { record in
                    var copy = record
                    copy.coupling = change(record)
                    return copy
                },
                warnings: file.warnings
            )
        }
        let placed = file.records.first?.coupling?.parameters

        #expect(Self.checkBodies(file, rendered))
        PlantedDefect.expectDetected("chained keys counted in the headline", sourceLocation: #_sourceLocation) {
            Self.checkBodies(edited { Self.countingChained($0.coupling) }, rendered)
        }
        PlantedDefect.expectDetected("an accessor that keeps its parameters", sourceLocation: #_sourceLocation) {
            Self.checkBodies(
                edited { record in
                    guard record.accessorKind == "set", let coupling = record.coupling else {
                        return record.coupling
                    }
                    return FunctionCoupling(
                        status: coupling.status,
                        fanOut: coupling.fanOut,
                        parameters: placed,
                        common: coupling.common
                    )
                },
                rendered
            )
        }
    }
}

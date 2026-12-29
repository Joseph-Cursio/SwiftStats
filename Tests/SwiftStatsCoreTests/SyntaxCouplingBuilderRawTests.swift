import SwiftCodeMetrics
@testable import SwiftStatsCore
import Testing

/// The raw values `SyntaxCouplingBuilder` reads (M7b, design §1.5), walked
/// both ways: each of SwiftCodeMetrics' gives the SwiftStats case that
/// mirrors it, each SwiftStats case is reached from one raw value alone,
/// and any other text gives nil: texts near a raw value, and the values of
/// the other three helpers. The mirrors are switches with no default, one
/// from SwiftCodeMetrics' enum and one back to the raw text, so a case
/// added on either side stops this file compiling. SwiftCodeMetrics' type
/// kind has a name that both modules declare, so it is reached through a
/// value of it.
@Suite("Syntax coupling builder: raw values", .tags(.pbt))
struct SyntaxCouplingBuilderRawTests {
    /// SwiftCodeMetrics' edge kinds.
    static let edgeKinds = [
        "body", "case_payload", "conformance", "constraint", "inheritance", "refinement", "signature",
        "stored_property", "typealias", "wrapper"
    ]
    /// Its target classes.
    static let targetClasses = ["concrete", "namespace", "protocol", "view"]
    /// Its type kinds.
    static let typeKinds = ["actor", "class", "enum", "extension_group", "protocol", "struct"]
    /// Its reasons for no cohesion.
    static let nullReasons = ["fewer_than_two_members", "no_state_use", "no_stored_properties", "not_applicable_kind"]
    /// Texts near a raw value that none of the four has.
    static let nearMisses = [
        "", "Class", "PROTOCOL", "extensionGroup", "extension group", "typealias ", "stored-property", "no_state_used",
        "record"
    ]

    /// The SwiftStats edge kind that mirrors one of SwiftCodeMetrics'.
    static let edgeMirror = { @Sendable (kind: EdgeKind) -> SyntaxTypeEdge.Kind in
        switch kind {
        case .body:
            .body
        case .casePayload:
            .casePayload
        case .conformance:
            .conformance
        case .constraint:
            .constraint
        case .inheritance:
            .inheritance
        case .refinement:
            .refinement
        case .signature:
            .signature
        case .storedProperty:
            .storedProperty
        case .typealias:
            .typeAlias
        case .wrapper:
            .wrapper
        }
    }
    /// An edge kind's raw text.
    static let edgeText = { @Sendable (kind: SyntaxTypeEdge.Kind) -> String in
        switch kind {
        case .body:
            "body"
        case .casePayload:
            "case_payload"
        case .conformance:
            "conformance"
        case .constraint:
            "constraint"
        case .inheritance:
            "inheritance"
        case .refinement:
            "refinement"
        case .signature:
            "signature"
        case .storedProperty:
            "stored_property"
        case .typeAlias:
            "typealias"
        case .wrapper:
            "wrapper"
        }
    }

    /// Every raw value of the four that isn't in `own`, and the near
    /// misses.
    static func strangers(to own: [String]) -> [String] {
        nearMisses + (edgeKinds + targetClasses + typeKinds + nullReasons).filter { own.contains($0) == false }
    }

    /// The SwiftStats target class that mirrors one of SwiftCodeMetrics'.
    static func classMirror(_ targetClass: TargetClass) -> SyntaxTypeEdge.TargetClass {
        switch targetClass {
        case .concrete:
            .concrete
        case .namespace:
            .namespace
        case .protocol:
            .protocolType
        case .view:
            .view
        }
    }

    /// A target class's raw text.
    static func classText(_ targetClass: SyntaxTypeEdge.TargetClass) -> String {
        switch targetClass {
        case .concrete:
            "concrete"
        case .namespace:
            "namespace"
        case .protocolType:
            "protocol"
        case .view:
            "view"
        }
    }

    /// A type kind's raw text.
    static func kindText(_ kind: SyntaxTypeValues.Kind) -> String {
        switch kind {
        case .actor:
            "actor"
        case .classType:
            "class"
        case .enumType:
            "enum"
        case .extensionGroup:
            "extension_group"
        case .protocolType:
            "protocol"
        case .structType:
            "struct"
        }
    }

    /// The SwiftStats null reason that mirrors one of SwiftCodeMetrics'.
    static func reasonMirror(_ reason: CohesionNullReason) -> SyntaxTypeValues.NullReason {
        switch reason {
        case .fewerThanTwoMembers:
            .fewerThanTwoMembers
        case .noStateUse:
            .noStateUse
        case .noStoredProperties:
            .noStoredProperties
        case .notApplicableKind:
            .notApplicableKind
        }
    }

    /// A null reason's raw text.
    static func reasonText(_ reason: SyntaxTypeValues.NullReason) -> String {
        switch reason {
        case .fewerThanTwoMembers:
            "fewer_than_two_members"
        case .noStateUse:
            "no_state_use"
        case .noStoredProperties:
            "no_stored_properties"
        case .notApplicableKind:
            "not_applicable_kind"
        }
    }

    /// Whether `helper` gives each of `raws` the case `mirror` does, whose
    /// text is that raw value and which no other gives, and nil for every
    /// text of another helper or near one, for which `mirror` has none
    /// either. Records an issue that lists what fails.
    static func check<Case: Hashable>(
        _ raws: [String],
        helper: (String) -> Case?,
        mirror: (String) -> Case?,
        text: (Case) -> String
    ) -> Bool {
        var wrong: [String] = []
        for raw in raws where mirror(raw) == nil || helper(raw) != mirror(raw) || helper(raw).map(text) != raw {
            wrong.append("\"\(raw)\" gives \(helper(raw).map(text) ?? "nil")")
        }
        for raw in strangers(to: raws) where mirror(raw) != nil || helper(raw) != nil {
            wrong.append("\"\(raw)\", no raw value, gives \(helper(raw).map(text) ?? "nil")")
        }
        if Set(raws.compactMap(helper)).count != raws.count {
            wrong.append("two raw values give one case")
        }
        if wrong.isEmpty == false {
            Issue.record(Comment(rawValue: wrong.joined(separator: "; ")))
        }
        return wrong.isEmpty
    }

    /// Whether `helper` maps the edge kinds as it should.
    static func checkEdgeKinds(_ helper: (String) -> SyntaxTypeEdge.Kind?) -> Bool {
        check(edgeKinds, helper: helper, mirror: { EdgeKind(rawValue: $0).map(edgeMirror) }, text: edgeText)
    }

    @Test("each edge kind gives the case that mirrors it, and any other text none")
    func edgeKindsMap() {
        #expect(Self.checkEdgeKinds(SyntaxCouplingBuilder.edgeKind))
    }

    @Test("each target class gives the case that mirrors it, and any other text none")
    func targetClassesMap() {
        #expect(Self.check(
            Self.targetClasses,
            helper: SyntaxCouplingBuilder.targetClass,
            mirror: { TargetClass(rawValue: $0).map(Self.classMirror) },
            text: Self.classText
        ))
    }

    @Test("each type kind gives the case that mirrors it, and any other text none")
    func typeKindsMap() throws {
        let harness = try SyntaxCouplingHarness.single("struct Alpha {}\n")
        let sample = try #require(harness.syntax.modules.first?.analysis.types.first)
        let kinds = type(of: sample.kind)
        let mirror = { (raw: String) -> SyntaxTypeValues.Kind? in
            kinds.init(rawValue: raw).map { kind in
                switch kind {
                case .actor:
                    .actor
                case .class:
                    .classType
                case .enum:
                    .enumType
                case .extensionGroup:
                    .extensionGroup
                case .protocol:
                    .protocolType
                case .struct:
                    .structType
                }
            }
        }
        #expect(Self.check(
            Self.typeKinds,
            helper: SyntaxCouplingBuilder.kind,
            mirror: mirror,
            text: Self.kindText
        ))
    }

    @Test("each reason for no cohesion gives the case that mirrors it, and any other text none")
    func nullReasonsMap() {
        #expect(Self.check(
            Self.nullReasons,
            helper: SyntaxCouplingBuilder.nullReason,
            mirror: { CohesionNullReason(rawValue: $0).map(Self.reasonMirror) },
            text: Self.reasonText
        ))
    }

    @Test("a raw value no case names has a warning of its own words, on no file")
    func unknownWords() {
        let unknown = SyntaxCouplingBuilder.unknown("edge kind", "record")
        #expect(unknown.message == "unknown SwiftCodeMetrics edge kind \"record\"")
        #expect(unknown.file.isEmpty)
    }

    @Test("the walk detects an unknown value given the first case, and two cases swapped")
    func defectsDetected() {
        PlantedDefect.expectDetected(
            "an unknown edge kind reads as the first case",
            sourceLocation: #_sourceLocation
        ) {
            Self.checkEdgeKinds { SyntaxCouplingBuilder.edgeKind($0) ?? .body }
        }
        PlantedDefect.expectDetected("two edge kinds are swapped", sourceLocation: #_sourceLocation) {
            Self.checkEdgeKinds { raw in
                switch SyntaxCouplingBuilder.edgeKind(raw) {
                case .signature:
                    .storedProperty
                case .storedProperty:
                    .signature
                case let other:
                    other
                }
            }
        }
    }
}

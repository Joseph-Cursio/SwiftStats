//
//  SyntaxDraftPBT+EdgeChecks.swift
//  SwiftStatsCoreTests
//
//  The shared check of `storedEdgesAreTheDraftsReferences` (M7b PBT round
//  2, R2.2), stating its law once and recording an issue per part that
//  fails: each stored local's `localTo` names one of the model's
//  functions, one to one (R2.1's map); the stored edges, by endpoint keys,
//  are the model's, none stored twice; each edge's kinds and first place
//  are admitted by the model's, its kinds stored once each in ascending
//  raw value order; and the stored cycles' member sets are the
//  components over the model's edges. Files are compared by Unicode
//  scalars (`SyntaxDraftModel.Place.isAt`).
//

@testable import SwiftStatsCore
import Testing

extension SyntaxDraftPBT {
    /// An edge's two endpoints, by the model's keys.
    struct EdgeEnds: Hashable {
        /// The naming type.
        let source: SyntaxDraftModel.Key
        /// The named type.
        let target: SyntaxDraftModel.Key
    }

    /// `identity`'s key in the model's terms, its `localTo` text read
    /// through `functions` by its Unicode scalars; a text `functions`
    /// lacks gives no function.
    static func key(
        of identity: SyntaxTypeIdentity,
        functions: [[Unicode.Scalar]: SyntaxDraftModel.Enclosing]
    ) -> SyntaxDraftModel.Key {
        SyntaxDraftModel.Key(
            module: identity.module,
            typePath: identity.typePath,
            kindClass: identity.kindClass == .group ? .extensionGroup : .nominal,
            localTo: identity.localTo.isEmpty ? nil : functions[Array(identity.localTo.unicodeScalars)]
        )
    }

    /// `identity`, readable: module, path, a group marked, a local's
    /// `localTo`.
    static func describe(_ identity: SyntaxTypeIdentity) -> String {
        "\(identity.module).\(identity.typePath)" + (identity.kindClass == .group ? " [group]" : "")
            + (identity.localTo.isEmpty ? "" : " in '\(identity.localTo)'")
    }

    /// `edge`, readable: its endpoints, kinds and first place, as stored.
    static func describe(_ edge: SyntaxTypeEdge) -> String {
        "\(describe(edge.source)) -> \(describe(edge.target)) "
            + "{\(edge.kinds.map(\.rawValue).joined(separator: ", "))} first "
            + (edge.file.map { "\($0):\(edge.line.map(String.init) ?? "no line")" } ?? "none")
    }

    /// Whether the edges and cycles `report` holds, from a scan of
    /// `draft`, are `SyntaxDraftModel`'s (design §2.4, §3.3; Spec §9.4,
    /// §10.3). Records an issue for each part that fails.
    static func checkEdges(of draft: SyntaxModuleDraft, report: SyntaxCouplingReport) -> Bool {
        let model = SyntaxDraftModel.edges(of: draft)
        let (functions, mapped) = localFunctions(stored: report.types, expected: SyntaxDraftModel.types(of: draft))
        let (stored, unique) = storedEdges(report.typeEdges, functions: functions)
        guard unique else {
            return false
        }
        var passed = mapped
        var expected: [EdgeEnds: SyntaxDraftModel.StoredEdge] = [:]
        for edge in model {
            let ends = EdgeEnds(source: edge.source, target: edge.target)
            if let first = expected[ends] {
                Issue.record("the model gives one pair two edges: \(first) and \(edge)")
                passed = false
            }
            expected[ends] = edge
            guard let found = stored[ends] else {
                Issue.record("the model's edge isn't stored: \(edge)")
                passed = false
                continue
            }
            passed = checkEdgeFields(edge, found) && passed
        }
        let extra = stored.filter { expected[$0.key] == nil }.map { describe($0.value) }.sorted()
        for edge in extra {
            Issue.record("a stored edge the model doesn't give: \(edge)")
        }
        passed = checkCycles(report.typeCycles, over: model, functions: functions) && passed
        return passed && extra.isEmpty
    }

    /// The stored `edges` by their endpoints' keys, and whether no two
    /// share a pair, recording an issue for each pair that two share.
    private static func storedEdges(
        _ edges: [SyntaxTypeEdge],
        functions: [[Unicode.Scalar]: SyntaxDraftModel.Enclosing]
    ) -> (edges: [EdgeEnds: SyntaxTypeEdge], unique: Bool) {
        var stored: [EdgeEnds: SyntaxTypeEdge] = [:]
        var unique = true
        for edge in edges {
            let ends = EdgeEnds(
                source: key(of: edge.source, functions: functions),
                target: key(of: edge.target, functions: functions)
            )
            if let first = stored[ends] {
                Issue.record("two stored edges join one pair: \(describe(first)) and \(describe(edge))")
                unique = false
            }
            stored[ends] = edge
        }
        return (stored, unique)
    }

    /// Whether `found`, stored for `edge`'s pair, has kinds `edge.kinds`
    /// admits, each once in ascending raw value order (M7b design §1.3,
    /// §2.4: sorted raw values, by their Unicode scalars here), and a
    /// first place `edge.first` admits. Records an issue for each that it
    /// hasn't.
    static func checkEdgeFields(_ edge: SyntaxDraftModel.StoredEdge, _ found: SyntaxTypeEdge) -> Bool {
        let raws = found.kinds.map(\.rawValue)
        let kinds = Set(raws)
        let kindsAdmitted = edge.kinds.admits(kinds)
        if kindsAdmitted == false {
            Issue.record("\(edge): stored with kinds {\(kinds.sorted().joined(separator: ", "))}")
        }
        let ascending = zip(raws, raws.dropFirst()).allSatisfy { lower, higher in
            lower.unicodeScalars.lexicographicallyPrecedes(higher.unicodeScalars)
        }
        if ascending == false {
            Issue.record("\(edge): kinds stored as [\(raws.joined(separator: ", "))], not once each in ascending order")
        }
        let firstAdmitted = edge.first.admits(file: found.file, line: found.line)
        if firstAdmitted == false {
            let place = found.file.map { "\($0):\(found.line.map(String.init) ?? "no line")" } ?? "none"
            Issue.record("\(edge): stored with its first reference at \(place)")
        }
        return kindsAdmitted && ascending && firstAdmitted
    }

    /// Whether the stored `cycles`' member sets, by key, are the
    /// components of two or more over the model's `edges` (§10.3), each
    /// member named once and no set stored twice. Records an issue for
    /// each cycle that differs.
    static func checkCycles(
        _ cycles: [SyntaxCouplingReport.TypeCycle],
        over edges: [SyntaxDraftModel.StoredEdge],
        functions: [[Unicode.Scalar]: SyntaxDraftModel.Enclosing]
    ) -> Bool {
        let expected = Set(SyntaxDraftModel.cycles(over: edges))
        var stored: Set<Set<SyntaxDraftModel.Key>> = []
        var passed = true
        for cycle in cycles {
            let members = cycle.members.map { key(of: $0, functions: functions) }
            let named = Set(members)
            if named.count != members.count {
                Issue.record("stored cycle \(cycle.number) names a type twice: \(cycle.members.map(describe))")
                passed = false
            }
            if stored.insert(named).inserted == false {
                Issue.record("two stored cycles have one member set: \(cycle.members.map(describe))")
                passed = false
            }
        }
        let readable = { (cycle: Set<SyntaxDraftModel.Key>) in
            cycle.map(SyntaxDraftModel.describe).sorted().joined(separator: ", ")
        }
        for cycle in expected.subtracting(stored).map(readable).sorted() {
            Issue.record("the model's cycle isn't stored: {\(cycle)}")
            passed = false
        }
        for cycle in stored.subtracting(expected).map(readable).sorted() {
            Issue.record("a stored cycle the model doesn't give: {\(cycle)}")
            passed = false
        }
        return passed
    }
}

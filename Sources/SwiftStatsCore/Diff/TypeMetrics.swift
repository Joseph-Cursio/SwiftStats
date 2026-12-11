//
//  TypeMetrics.swift
//  SwiftStatsCore
//
//  The metrics `diff` compares for a pair of syntax types (M7b, design
//  §8.2): NOM, weighted methods by cognitive complexity and by decisions,
//  LCOM4, `ceTotal` and cycle membership (0 or 1), better lower; and
//  `caWithinModule`, `ceFamily`, NOA and the number of unresolved names,
//  neutral. A null on either side is no delta. A change of kind, of LCOM4
//  between null and a number, or of its null reason, is a fact, never
//  better or worse. Cycle numbers aren't compared, since they renumber;
//  edges, import pairs and cycles show only through these counts and the
//  roll-ups.
//

/// Compares syntax types across two snapshots.
enum TypeMetrics {
    /// The per-type block of a diff from `old` to `new`: every added,
    /// removed and changed type, in identity order (code points), the
    /// unchanged ones left out.
    static func deltas(_ old: [SyntaxTypeValues], _ new: [SyntaxTypeValues]) -> [TypeDelta] {
        let pairing = TypePairing.pair(old, new)
        let added = pairing.unmatchedNew.map { unmatched($0, status: .added) }
        let removed = pairing.unmatchedOld.map { unmatched($0, status: .removed) }
        let changed = pairing.pairs.compactMap { delta($0.0, $0.1) }
        return (added + removed + changed).sorted { SyntaxTypeIdentity.precedes($0.identity, $1.identity) }
    }

    /// `type`, on one side only, with no metrics and no facts: a null on
    /// the other side is no delta.
    static func unmatched(_ type: SyntaxTypeValues, status: TypeDelta.Status) -> TypeDelta {
        TypeDelta(identity: type.identity, status: status, metrics: [], facts: [])
    }

    /// The change from `old` to `new`, one type on both sides; nil when
    /// no metric and no fact changed.
    static func delta(_ old: SyntaxTypeValues, _ new: SyntaxTypeValues) -> TypeDelta? {
        let before = values(of: old)
        let after = values(of: new)
        let metrics = Set(before.keys).union(after.keys).sorted().compactMap { name -> MetricDelta? in
            guard let previous = before[name], let next = after[name], previous != next else {
                return nil
            }
            return MetricDelta(metric: name, before: previous, after: next)
        }
        let facts = facts(old, new)
        guard metrics.isEmpty == false || facts.isEmpty == false else {
            return nil
        }
        return TypeDelta(identity: new.identity, status: .changed, metrics: metrics, facts: facts)
    }

    /// Each compared metric of `type` that has a value.
    static func values(of type: SyntaxTypeValues) -> [String: Double] {
        let optional: [String: Int?] = [
            "nom": type.nom,
            "wmcCognitive": type.wmcCognitive,
            "wmcDecisions": type.wmcDecisions,
            "lcom4": type.lcom4,
            "ceTotal": type.ceTotal,
            "inCycle": type.cycle == nil ? 0 : 1,
            "caWithinModule": type.caWithinModule,
            "ceFamily": type.ceFamily,
            "noa": type.noa,
            "unresolvedTypeRefs": type.unresolvedTypeRefs.count
        ]
        return optional.compactMapValues(\.self).mapValues(Double.init)
    }

    /// The facts that changed from `old` to `new`: the kind, then LCOM4
    /// when exactly one side has none or both have none for different
    /// reasons. The arrow is U+2192.
    static func facts(_ old: SyntaxTypeValues, _ new: SyntaxTypeValues) -> [String] {
        var facts: [String] = []
        if old.kind != new.kind {
            facts.append("kind: \(old.kind.rawValue) → \(new.kind.rawValue)")
        }
        let (oldDefined, newDefined) = (old.lcom4 != nil, new.lcom4 != nil)
        let reasonChanged = oldDefined == false && newDefined == false && old.lcom4NullReason != new.lcom4NullReason
        if oldDefined != newDefined || reasonChanged {
            facts.append("lcom4: \(lcom4(old)) → \(lcom4(new))")
        }
        return facts
    }

    /// LCOM4 as a fact reads it: the number, or why there is none.
    private static func lcom4(_ type: SyntaxTypeValues) -> String {
        type.lcom4.map(String.init) ?? type.lcom4NullReason?.rawValue ?? "null"
    }
}

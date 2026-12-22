//
//  FamilyMatcher.swift
//  SwiftStatsCore
//
//  Matches function families between two snapshots (PRD §6.6): by key, then
//  by key apart from its file-scoped part, then, when the index compares, by
//  the roots' primary USR (M7, design §10.3), then by a unique non-trivial
//  body hash: one whose body is more than one stripped line on both sides
//  (decided 2026-12-01), so the match doesn't depend on which snapshot is
//  older. Everything else is added or removed. A key several families
//  hold, on either side or both, is warned of once and left to the later
//  rules (decided 2026-12-04): they may still match its families, though
//  the body hash matches no identical copies, and the rest are added or
//  removed. Keys and USRs are ordered in NFC by their bytes
//  (`NFC.precedes`, decided 2026-12-08): the order only lists the
//  warnings and the matches, and never decides which families match.
//

/// Matches families between an older and a newer snapshot.
enum FamilyMatcher {
    /// One matched pair of families.
    struct Match {
        /// The family in the older snapshot.
        let old: FunctionFamily
        /// The family in the newer snapshot.
        let new: FunctionFamily
        /// How they were matched.
        let method: MatchMethod
    }

    /// The outcome of matching.
    struct Result {
        /// The matched families, rule by rule, each rule's in an order
        /// that doesn't change from run to run: rule 1's by key, rule 3's
        /// by USR, and rules 2 and 4 in the older snapshot's order
        /// (decided 2026-12-04).
        let matches: [Match]
        /// Families only in the older snapshot.
        let removed: [FunctionFamily]
        /// Families only in the newer snapshot.
        let added: [FunctionFamily]
        /// Problems worth reporting.
        let warnings: [String]
    }

    /// The matches between `old` and `new`, and what is left on each side,
    /// with no USRs to match by (history, which reads no index).
    static func match(old: [FunctionFamily], new: [FunctionFamily]) -> Result {
        match(old: old, new: new, usrs: .empty)
    }

    /// The warning for `key`, held by several families on either side.
    static func sharedKeyWarning(_ key: String) -> String {
        "key held by several records, left to the later rules: \(key)"
    }

    /// The matches between `old` and `new`, and what is left on each side,
    /// with each side's primary USRs by record key from `usrs` (none
    /// unless the index compares).
    static func match(old: [FunctionFamily], new: [FunctionFamily], usrs: IndexFacts) -> Result {
        // 1. The same key, held by one family on each side. A key several
        // families hold on either side is warned of once, whichever side.
        let oldByID = Dictionary(grouping: old, by: \.id)
        let newByID = Dictionary(grouping: new, by: \.id)
        let shared = [oldByID, newByID].flatMap { byID in byID.filter { $0.value.count > 1 }.keys }
        let warnings = Set(shared).sorted(by: NFC.precedes).map(sharedKeyWarning)
        var matches: [Match] = []
        var leftOld: [FunctionFamily] = []
        for (id, families) in oldByID.sorted(by: { NFC.precedes($0.key, $1.key) }) {
            if families.count == 1, let others = newByID[id], others.count == 1 {
                matches.append(Match(old: families[0], new: others[0], method: .key))
            } else {
                leftOld += families
            }
        }
        let matchedNew = Set(matches.map(\.new.id))
        let leftNew = new.filter { matchedNew.contains($0.id) == false || (newByID[$0.id]?.count ?? 0) > 1 }

        // 2. The same key apart from ` @ <file>` and collision locations,
        // held by one family on each side.
        let paired = pairUnique(leftOld, leftNew) { KeyForm.withoutFile($0.id, file: $0.file) }
        matches += paired.pairs.map { Match(old: $0.0, new: $0.1, method: .fileScopedKey) }

        // 3. The same primary USR on the roots, held by one root on each
        // side, of the same kind.
        let byUSR = matchByUSR(paired.unmatchedOld, paired.unmatchedNew, usrs: usrs)
        matches += byUSR
        let usrOld = Set(byUSR.map(\.old.identity))
        let usrNew = Set(byUSR.map(\.new.identity))
        let leftByUSR = (
            old: paired.unmatchedOld.filter { usrOld.contains($0.identity) == false },
            new: paired.unmatchedNew.filter { usrNew.contains($0.identity) == false }
        )

        // 4. A unique body hash, non-trivial on both sides, with the same
        // kind and module.
        let byHash = matchByHash(leftByUSR.old, leftByUSR.new)
        let hashOld = Set(byHash.map(\.old.identity))
        let hashNew = Set(byHash.map(\.new.identity))
        return Result(
            matches: matches + byHash,
            removed: leftByUSR.old.filter { hashOld.contains($0.identity) == false },
            added: leftByUSR.new.filter { hashNew.contains($0.identity) == false },
            warnings: warnings
        )
    }

    /// Matches the families of `old` and `new` whose roots' primary USR in
    /// `usrs` is held by exactly one root on each side, the two families
    /// of the same kind, in USR order. A computed property's accessors
    /// have no root, so no USR to match by.
    private static func matchByUSR(_ old: [FunctionFamily], _ new: [FunctionFamily], usrs: IndexFacts) -> [Match] {
        let oldByUSR = byRootUSR(old, usrs: usrs.old)
        let newByUSR = byRootUSR(new, usrs: usrs.new)
        return oldByUSR.keys.sorted(by: SpelledName.precedes).compactMap { usr in
            guard let families = oldByUSR[usr], families.count == 1,
                  let others = newByUSR[usr], others.count == 1,
                  families[0].kind == others[0].kind else {
                return nil
            }
            return Match(old: families[0], new: others[0], method: .usr)
        }
    }

    /// `families` with a root that has a primary USR in `usrs` (by record
    /// key), grouped by it.
    private static func byRootUSR(
        _ families: [FunctionFamily],
        usrs: [String: String]
    ) -> [SpelledName: [FunctionFamily]] {
        var groups: [SpelledName: [FunctionFamily]] = [:]
        for family in families {
            if let root = family.root, let usr = usrs[root.key] {
                groups[SpelledName(usr), default: []].append(family)
            }
        }
        return groups
    }

    /// Pairs the families whose `form` is held by exactly one family on
    /// each side, in `old`'s order; a form shared by several is no
    /// evidence of which is which.
    private static func pairUnique(
        _ old: [FunctionFamily],
        _ new: [FunctionFamily],
        form: (FunctionFamily) -> String
    ) -> Pairing<FunctionFamily> {
        let oldGroups = Dictionary(grouping: old, by: form)
        let newGroups = Dictionary(grouping: new, by: form)
        var pairs: [(FunctionFamily, FunctionFamily)] = []
        var paired: Set<String> = []
        for family in old {
            let key = form(family)
            if oldGroups[key]?.count == 1, let others = newGroups[key], others.count == 1 {
                pairs.append((family, others[0]))
                paired.insert(key)
            }
        }
        return Pairing(
            pairs: pairs,
            unmatchedOld: old.filter { paired.contains(form($0)) == false },
            unmatchedNew: new.filter { paired.contains(form($0)) == false }
        )
    }

    /// Matches families whose body hash, kind and module occur once on each
    /// side and whose bodies, braces aside, each have more than one stripped
    /// line: the body hash ignores layout, so one side's body can be one
    /// line and the other's several, and a one-line body on either side is
    /// no evidence, whichever side is older (decided 2026-12-01). The
    /// matches come in `old`'s order, not a dictionary's, which changes
    /// from run to run.
    private static func matchByHash(_ old: [FunctionFamily], _ new: [FunctionFamily]) -> [Match] {
        let signature: (FunctionFamily) -> String = { "\($0.bodyHash)\u{0}\($0.kind.rawValue)\u{0}\($0.module)" }
        let oldBySignature = Dictionary(grouping: old, by: signature)
        let newBySignature = Dictionary(grouping: new, by: signature)
        return old.compactMap { family in
            let value = signature(family)
            guard oldBySignature[value]?.count == 1, family.bodyLines > 1,
                  let others = newBySignature[value], others.count == 1, others[0].bodyLines > 1 else {
                return nil
            }
            return Match(old: family, new: others[0], method: .bodyHash)
        }
    }
}

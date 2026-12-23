//
//  DivergentClones.swift
//  SwiftStatsCore
//
//  Divergent clones (PRD §8): copies of one piece of code where one copy
//  changed since an earlier snapshot and another didn't, perhaps a fix
//  made in one place only. The pool is the earlier snapshot's clone
//  classes with two or more copies whose units all match a production
//  family outside generated files with known history now. A unit changed
//  when a non-sweep commit since then changed its family, a hunk of the
//  diff since then lies in its lines, and the code shows that such a
//  commit edited it; so an edit elsewhere in the host, a sweep, code that
//  only moved, or, when no sweep edited it too, an edit later reverted
//  reads as unchanged. Units pair into slots across copies (`CloneSlots`): by position for subtree and sequence
//  classes with equal unit counts, else by signature when a copy has
//  several and the functions are alike, else one slot of each copy's unit.
//  A class is listed when a slot has a changed and an unchanged unit,
//  scored by those slots' lines per copy beyond the first; nested classes
//  fold into the class holding them. The signal isn't ranked. On a
//  snapshot with uncommitted changes, only commits are compared: the
//  changes since run to its commit, and the rule says uncommitted changes
//  aren't compared.
//

/// The divergent-clones signal.
enum DivergentClones {
    /// Why the signal is left out when no earlier snapshot has clone data.
    /// A commit that already has a snapshot keeps it under plain `diff`
    /// and `backfill`, so the first remedy rescans.
    static let noEarlier = "no earlier snapshot with clone data; scan an older commit with SwiftCloneDetector "
        + "(`swiftstats diff <rev> --rescan`, or `backfill --with-tools` for commits not yet scanned)"

    /// What the rule adds on a snapshot with uncommitted changes, whose
    /// changes since run to its commit.
    static let uncommitted = "uncommitted changes aren't compared"

    /// The rule as reports state it, before the classes are counted.
    static let rule = "clone classes of an earlier snapshot with a copy changed since (its code edited by a "
        + "non-sweep commit, not only moved) and an alike copy unchanged"

    /// The signal over `inputs`; nil without an earlier snapshot.
    static func compute(_ inputs: SignalInputs) -> SignalComputation? {
        guard let earlier = inputs.earlier else {
            return nil
        }
        let sinceCommit = earlier.info.git.commit ?? ""
        let copies = inputs.copies ?? EarlierCopies(of: earlier, inputs: inputs)
        let members = copies.classes.compactMap { member($0.cloneClass, copies: $0.units, code: inputs.code) }
        let kept = CloneFolding.folded(members, cloneClass: \.cloneClass) { $0.holds($1) }
        let foldedCount = kept.reduce(0) { $0 + $1.folded.count }
        var since = inputs.earlierNote ?? String(sinceCommit.prefix(MarkdownSignals.shortLength))
        if inputs.snapshot.info.git.isDirty {
            since += ", to \((inputs.snapshot.info.git.commit ?? "").prefix(MarkdownSignals.shortLength)); "
                + uncommitted
        }
        return SignalComputation(
            rule: rule + "; since \(since); \(copies.skipped) copies with no production family outside generated "
                + "files with known history now are skipped; \(foldedCount) classes nested in a listed one are "
                + "folded into it",
            candidates: copies.classes.count,
            scored: kept.map { item($0.member, folded: $0.folded, sinceCommit: sinceCommit) }
        )
    }

    /// `cloneClass` as a member, when one of its slots has a changed and an
    /// unchanged unit; nil when none does.
    private static func member(
        _ cloneClass: CloneClass,
        copies: [[CopyUnit]],
        code: CopyCode
    ) -> DivergentMember? {
        let diverging = CloneSlots.slots(cloneClass.pass, copies: copies, code: code).filter { slot in
            let units = slot.compactMap(\.self)
            return units.contains(where: \.changed) && units.contains { $0.changed == false }
        }
        guard diverging.isEmpty == false else {
            return nil
        }
        // Copy by copy, so the lists read in the copies' order.
        let byCopy = copies.indices.map { index in diverging.compactMap { $0[index] } }
        let units = byCopy.flatMap(\.self)
        let slots = diverging.map { $0.compactMap(\.self) }
        return DivergentMember(
            cloneClass: cloneClass,
            copies: byCopy.filter { $0.isEmpty == false }.count,
            linesBySlotSize: Dictionary(
                slots.map { ($0.count, $0.reduce(0) { $0 + $1.unit.lines }) },
                uniquingKeysWith: +
            ),
            changed: unique(units.filter(\.changed)),
            unchanged: unique(units.filter { $0.changed == false })
        )
    }

    /// `units` with each family once, in order.
    private static func unique(_ units: [CopyUnit]) -> [CopyUnit] {
        var seen: Set<FamilyRef> = []
        return units.filter { seen.insert($0.ref).inserted }
    }

    /// The item for `member`, about its first unchanged copy, with the
    /// earlier ordinals of the classes folded into it.
    private static func item(_ member: DivergentMember, folded: [Int], sinceCommit: String) -> SignalScore {
        let subject = member.unchanged[0].family
        let cloneClass = member.cloneClass
        let draft = SignalItem.Draft(
            subject: subject.id,
            file: subject.file,
            line: subject.startLine,
            clone: SignalItem.Clone(
                ordinal: cloneClass.ordinal,
                pass: cloneClass.pass,
                exact: cloneClass.exact,
                mass: cloneClass.mass,
                lines: member.lines,
                copies: member.copies,
                churn: nil,
                divergence: SignalItem.Divergence(
                    sinceCommit: sinceCommit,
                    folded: folded,
                    changed: member.changed.map(\.copy),
                    unchanged: member.unchanged.map(\.copy)
                ),
                coverage: nil,
                mutation: nil
            )
        )
        let order = SignalSortKey([
            .number(-member.score),
            .number(-Double(cloneClass.mass)),
            .number(Double(member.kind.rank)),
            .text(subject.id),
            .text(subject.file),
            .number(Double(subject.startLine)),
            .number(Double(cloneClass.ordinal))
        ])
        return SignalScore(draft, score: member.score, sortKey: order)
    }
}

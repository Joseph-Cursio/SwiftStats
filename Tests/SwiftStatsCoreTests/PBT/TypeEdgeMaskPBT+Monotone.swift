//
//  TypeEdgeMaskPBT+Monotone.swift
//  SwiftStatsCoreTests
//
//  The property that taking reference occurrences out of a recorded index
//  only takes away from the type edges (M7b, design §5.1, §5.2), over the
//  drop-only variants of the two recordings (`IndexVariant.dropOnly`): the
//  law's two halves, what may be left and what must be gone, and the
//  property. Its examples and meta-tests are in `+MonotoneExamples`.
//

import PropertyBased
@testable import SwiftStatsCore
import Testing

extension TypeEdgeMaskPBT {
    /// The base runs of `droppingOccurrencesOnlyRemoves`, the engine's 100.
    /// The rarest required label comes in 226 of 1,000 draws
    /// (`IndexDropGenTests`), so design D14 with the margin of a half asks
    /// for ln(10⁻⁶) / ln(1 - 0.226 / 1.5), which is 85.
    static let dropRuns = 100
    /// The labels that must fire.
    static let dropAntecedents = [
        IndexDropTable.losesRow, IndexDropTable.clearsBit, IndexDropTable.dropsMentionRow,
        IndexDropTable.outlivesMention
    ]

    /// `rows` by the referenced type and the referrer.
    private static func byPair(_ rows: [TypeEdges.Row]) -> [TypeEdgeMaskModel.Pair: TypeEdges.Row] {
        Dictionary(rows.map { row in
            let referrer = switch row.from {
            case let .owner(usr, _):
                "0|\(usr)"

            case .container(let description):
                "1|\(description)"
            }
            return (TypeEdgeMaskModel.Pair(referenced: row.toUsr, referrer: referrer), row)
        }) { first, _ in first }
    }

    /// The types of each cycle of `types`.
    private static func cycles(_ types: [IndexTypeRow]) -> [Set<String>] {
        let numbered = types.compactMap { type in type.cycle.map { (number: $0, usr: type.usr) } }
        return Dictionary(grouping: numbered, by: \.number).values.map { Set($0.map(\.usr)) }
    }

    /// What `row` has that `original`, the same row of the unedited
    /// recording, doesn't allow, in words. A row whose qualifying mention's
    /// member was dropped may gain another site: nothing says any more that
    /// the member is a nested type. If the mention is plain then, its bit is
    /// the one of where it stands (erratum E17): the foreign one needs a
    /// reference abroad, the other, on an owner's row, one at home. No draw
    /// of a thousand gains a site; examples hold these clauses.
    static func gains(_ row: TypeEdges.Row, over original: TypeEdges.Row) -> [String] {
        let gained = row.mask.subtracting(original.mask)
        let sites = gained.intersection(siteBits)
        let isOwners = if case .owner = row.from { true } else { false }
        let isEarlier = row.file == original.file
            ? (row.line, row.column) < (original.line, original.column)
            : CodePointOrder.precedes(row.file, original.file)
        let found = [
            (gained.isSubset(of: siteBits), "a bit that is no site"),
            (sites.contains(.siteQualifier) == false, "a qualifier"),
            (sites.isEmpty || original.mask.contains(.siteQualifier), "a site, with no qualifier to lose"),
            (
                sites.contains(.siteForeignPlain) == false || row.mask.contains(.foreignTarget),
                "a foreign plain site, with no reference abroad"
            ),
            (
                sites.contains(.sitePlain) == false || isOwners == false || row.mask.contains(.ownerTarget),
                "a plain site at home, with no reference there"
            ),
            (isEarlier == false, "an earlier first place")
        ]
        return found.filter { $0.0 == false }.map(\.1)
    }

    /// Whether `variant`, the coupling of a recording some references were
    /// dropped from, has nothing that `original`, the unedited one's,
    /// hasn't: its rows are among the original's, each with no bit more but
    /// a site where a qualifier may be lost, and no earlier first place; no
    /// type has more referrers of any kind; each cycle lies in one of the
    /// original's; and no more mentions aren't found. That no row gains a
    /// qualifier and no token is lost rests on the two recordings: a
    /// pattern's case dropped without the type filed at its name would make
    /// the base a qualifier (`droppingTheCaseQualifies`), or leave a base
    /// that spells another name with no token; and a typealias dropped after
    /// a base would leave the base another class. Neither recording has such
    /// a place (`IndexDropGenTests` checks it).
    /// Records an issue for each law that fails.
    static func checkOnlyRemoves(_ variant: IndexCoupling, from original: IndexCoupling) -> Bool {
        let before = byPair(original.typeEdges.rows)
        let after = byPair(variant.typeEdges.rows)
        let added = after.keys.filter { before[$0] == nil }.map(\.description).sorted()
        let gained = after.compactMap { pair, row -> String? in
            let gains = before[pair].map { gains(row, over: $0) } ?? []
            return gains.isEmpty ? nil : "\(pair) \(gains.joined(separator: ", "))"
        }
        .sorted()
        let counts = Dictionary(original.types.map { ($0.usr, $0) }) { first, _ in first }
        let raised = variant.types.filter { type in
            guard let was = counts[type.usr] else {
                return true
            }
            return type.referrersSameModule > was.referrersSameModule
                || type.referrersOtherModules > was.referrersOtherModules || type.referrersTests > was.referrersTests
        }
        let known = cycles(original.types)
        let strays = cycles(variant.types).filter { cycle in known.contains { cycle.isSubset(of: $0) } == false }
        return FunctionIdentityPBT.holds(
            [
                (added.isEmpty, "adds rows: \(added.joined(separator: "; "))"),
                (gained.isEmpty, "gives rows more than they had: \(gained.joined(separator: "; "))"),
                (raised.isEmpty, "raises referrers of \(raised.map(\.usr).joined(separator: "; "))"),
                (strays.isEmpty, "makes cycles of \(strays.map { $0.sorted().joined(separator: ", ") })"),
                (
                    variant.typeEdges.siteNotFound <= original.typeEdges.siteNotFound,
                    "loses the tokens of \(variant.typeEdges.siteNotFound) mentions"
                )
            ],
            subject: "a recording with references dropped"
        )
    }

    /// Whether `rows`, left when every reference to each type of `dropped`
    /// is gone, hold no mention of one: no row to it has `typeMention` or a
    /// site, and each is there for a member, a case or an implicit
    /// reference; so a row that was in `original` for its mentions alone is
    /// gone. Records an issue naming the rows that break it.
    static func checkMentionsGone(
        _ rows: [TypeEdges.Row],
        original: [TypeEdges.Row],
        dropped: Set<SpelledName>
    ) -> Bool {
        let names = Set(dropped.map(\.text))
        let others: TypeEdgeMask = [.implicit, .memberCase, .member]
        let toDropped = byPair(rows).filter { names.contains($0.key.referenced) }
        let mentions = toDropped.filter { $0.value.mask.isDisjoint(with: siteBits.union(.typeMention)) == false }
        let empty = toDropped.filter { $0.value.mask.isDisjoint(with: others) }
        let kept = byPair(original).filter { pair, row in
            toDropped[pair] != nil && row.mask.isDisjoint(with: others)
        }
        let named = { (found: [TypeEdgeMaskModel.Pair: TypeEdges.Row]) in
            found.keys.map(\.description).sorted().joined(separator: "; ")
        }
        return FunctionIdentityPBT.holds(
            [
                (mentions.isEmpty, "keeps a mention in \(named(mentions))"),
                (empty.isEmpty, "keeps rows with no reference: \(named(empty))"),
                (kept.isEmpty, "keeps rows that were mentions alone: \(named(kept))")
            ],
            subject: "a recording with a type's references dropped"
        )
    }

    /// Invariant: with some reference occurrences gone, no extension's head
    /// among them, the rows are among the original's, with no other bit but
    /// a site for a lost qualifier, no earlier first place, no more
    /// referrers, no new cycle and no more tokens missing; and a type whose
    /// every reference is gone has no mention left, only rows by its
    /// members, cases or implicit references.
    /// Why it holds: design §5.1 (a row is there for its references, and
    /// first at the first of them) and §5.2 (its mask is their OR).
    /// Why it might not: an extension's head says whose its members are and
    /// a member's occurrence whether its base is a qualifier, so dropping
    /// either can add; heads are kept, and the second is allowed for.
    /// Oracle: metamorphic, against the unedited recording; planted
    /// defects: a row's last place kept for its first, a member counted as a
    /// mention, the mask replaced and not OR-ed, a member dropped beside a
    /// mention, a row kept after its last reference and a mention left
    /// behind (meta-tests).
    /// Tier: Strict (stop-ship).
    @Test(
        "dropping reference occurrences only removes type edge rows, bits, referrers and cycles",
        .timeLimit(PBTBudget.timeLimit)
    )
    func droppingOccurrencesOnlyRemoves() async throws {
        let harnesses = try Self.harnesses()
        defer { harnesses.forEach { $0.remove() } }
        let bases = try harnesses.map { try $0.run($0.source) }
        let tables = zip(harnesses, bases).map { IndexDropTable($0, input: $1.input) }
        let latch = FirstFailureLatch()
        let tally = AntecedentTally()
        await propertyCheck(count: PBTBudget.runs(Self.dropRuns), input: IndexVariant.dropOnly) { variant in
            PBTTrace.note(variant)
            let harness = harnesses[variant.fixture]
            let base = bases[variant.fixture]
            let drops = variant.drops(from: harness.source, keepsHeads: true)
            tables[variant.fixture].labels(drops).forEach(tally.fire)
            guard let run = try? harness.run(drops.applied(to: harness.source)) else {
                Issue.record("the edited recording couldn't be walked")
                return
            }
            let removes = Self.checkOnlyRemoves(run.coupling, from: base.coupling)
            let goes = Self.checkMentionsGone(
                run.coupling.typeEdges.rows,
                original: base.coupling.typeEdges.rows,
                dropped: drops.symbols
            )
            if removes == false || goes == false {
                PBTTrace.firstFailure(variant, latch: latch)
            }
        }
        tally.report()
        tally.requireFired(Self.dropAntecedents, unlessFailed: latch, sourceLocation: #_sourceLocation)
    }
}

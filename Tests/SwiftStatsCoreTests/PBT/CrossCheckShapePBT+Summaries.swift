//
//  CrossCheckShapePBT+Summaries.swift
//  SwiftStatsCoreTests
//
//  What the cross-check's block says around its items (M7b, design §6.2,
//  §6.3.1, §6.4, §6.6), against `CrossCheckShape`: how many members of each
//  family both sides have, the pairs left out, the tallies of the items'
//  kinds, the two fixed lists, and the pairs that explain each module value.
//  Each summary is a list of texts, so a failure prints the entries that
//  differ. No item shows an agreement, so nothing else sees one miscounted.
//

import PropertyBased
@testable import SwiftStatsCore
import Testing

extension CrossCheckShapePBT {
    /// One summary of a block.
    struct Summary: Equatable {
        /// What it says.
        let name: String
        /// Its entries, a text each.
        var entries: [String]
    }

    /// The summaries' base runs: the rarest required antecedent, a module
    /// pair both sides hold, comes in 84 of `CrossCheckFactsGenTests`' 1,000
    /// draws, so 300 runs miss it with chance `(1 - 0.084)^300`, about
    /// 4 × 10⁻¹² (design D14's 10⁻⁶, which asks for 158); an edge both sides
    /// hold that is merged from several stored ones comes in 101, and the
    /// rest in 115 or more. Some mistakes show in too few draws for these
    /// runs to be as sure of, or in none, and have facts made by hand (the
    /// rates are counted over 10,000 draws):
    /// - in `valuesExplainedByHand`, a value explained by the number of its
    ///   pairs whichever their side (23 of 1,000), a test target's import
    ///   explaining `caDirect` (15), an instability explained by the pairs
    ///   of one of its two parts (5), and a value classed though the index
    ///   has more than its pairs give (none: a drawn value is what its
    ///   syntax pairs give, or one more);
    /// - in `nestedReferrerAgrees`, a referrer that agrees only where its
    ///   index row is an edge too (15);
    /// - in `allAgreeingFacts`, a cycle counted as often as it is stored
    ///   (none).
    static let summaryRuns = 300
    /// The antecedents the summaries must reach: a member both sides hold of
    /// each kind, with several facts under one key and without; a pair left
    /// out for each reason; and a `package` edge to a target with no Swift
    /// source, with which the module's `cePackage` still agrees.
    static let summaryAntecedents = CrossCheckFactsGen.summaryLabels

    /// An entry for the module value `value` of `module`: whether it is
    /// classed, and the pairs that explain it, each as often as listed.
    private static func explanation(
        _ module: String,
        _ value: String,
        isClassed: Bool,
        by feeds: [CrossCheckShape.Feed]
    ) -> String {
        let pairs = feeds.map { "\($0.source) > \($0.target) \($0.side)" }.sorted()
        return "\(module) \(value) \(isClassed ? "classed" : "unclassified") \(pairs)"
    }

    /// The summaries `block` has, the items' numbers of `members` added to
    /// its own agreements.
    static func summaries(of block: CrossCheckReport) -> [Summary] {
        let listed = block.items.filter { item in
            guard case .indexReferrer(let referrer) = item.detail else {
                return true
            }
            return referrer.source != nil
        }
        let explained = block.items.compactMap { item -> String? in
            guard case .moduleValue(let value) = item.detail else {
                return nil
            }
            let feeds = value.explainedBy.map { pair in
                CrossCheckShape.Feed(source: pair.fromModule, target: pair.toModule, side: pair.side.rawValue)
            }
            return explanation(value.module, value.value, isClassed: item.kind != .unclassified, by: feeds)
        }
        return [
            Summary(name: "agreements", entries: block.agreements.map { "\($0.family.rawValue) \($0.count)" }),
            Summary(name: "members", entries: block.agreements.map { agreed in
                "\(agreed.family.rawValue) \(agreed.count + listed.count { $0.family == agreed.family })"
            }),
            Summary(name: "excluded", entries: [block.excluded].compactMap(\.self).map { excluded in
                "\(excluded.selfPairs) to itself, \(excluded.implicitModulePairs) to an implicit module"
            }),
            Summary(name: "counts", entries: block.counts.map { "\($0.kind.rawValue) \($0.count)" }),
            Summary(name: "countsBySide", entries: block.countsBySide.map { entry in
                "\(entry.kind.rawValue) \(entry.family?.rawValue ?? "-") \(entry.side?.rawValue ?? "-") \(entry.count)"
            }),
            Summary(name: "explanations", entries: explained.sorted()),
            Summary(name: "the fan-out kinds", entries: CrossCheckKind.notProducedInM7b.map(\.rawValue)),
            Summary(name: "the values of one side", entries: CrossCheckReport.noIndexCounterpart)
        ]
    }

    /// The summaries the shape model gives `facts`, whose block has `items`.
    /// A value's explanation reads which pair items have no listed kind, and
    /// the tallies read the items; both take the items as they are.
    static func modelled(_ facts: CrossCheckReference.Facts, items: [CrossCheckItem]) -> [Summary] {
        let listings = items.map(CrossCheckListing.init)
        let open = listings.filter { $0.family == "modulePairs" && $0.kind == "unclassified" }.map { pair in
            CrossCheckShape.Feed(source: pair.key[0], target: pair.key[1], side: pair.side ?? "-")
        }
        let values = CrossCheckShape.moduleValues(facts)
        let explained = values.filter { $0.agrees == false }.map { value in
            explanation(
                value.module,
                value.name,
                isClassed: value.isClassed(open: Set(open)),
                by: Array(value.explainedBy(open: Set(open)))
            )
        }
        let members = [
            CrossCheckShape.syntaxPairs(facts).union(CrossCheckShape.indexPairs(facts)).count,
            values.count,
            CrossCheckShape.syntaxEdges(facts).union(CrossCheckShape.indexEdges(facts)).count,
            CrossCheckShape.syntaxReferrers(facts).union(CrossCheckShape.indexOwners(facts)).count,
            CrossCheckShape.syntaxCycles(facts).union(CrossCheckShape.indexCycles(facts)).count
        ]
        let excluded = CrossCheckShape.excluded(facts)
        return [
            Summary(name: "agreements", entries: CrossCheckShape.agreements(facts).map { "\($0.family) \($0.count)" }),
            Summary(name: "members", entries: zip(CrossCheckShape.familyList, members).map { "\($0) \($1)" }),
            Summary(name: "excluded", entries: [
                "\(excluded.selfPairs) to itself, \(excluded.implicitModulePairs) to an implicit module"
            ]),
            Summary(name: "counts", entries: CrossCheckShape.counts(of: listings).map { "\($0.kind) \($0.count)" }),
            Summary(name: "countsBySide", entries: CrossCheckShape.countsBySide(of: listings).map { entry in
                "\(entry.kind) \(entry.family) \(entry.side ?? "-") \(entry.count)"
            }),
            Summary(name: "explanations", entries: explained.sorted()),
            Summary(name: "the fan-out kinds", entries: CrossCheckShape.notProducedInM7b),
            Summary(name: "the values of one side", entries: CrossCheckShape.noIndexCounterpart)
        ]
    }

    /// Where the summaries `found` differ from `expected`, the model's: each
    /// that does, with the first entries only one of them has.
    static func summaryFailures(_ found: [Summary], _ expected: [Summary]) -> [String] {
        let limit = 3
        return zip(found, expected).filter { $0 != $1 }.map { ours, theirs in
            let extra = ours.entries.filter { theirs.entries.contains($0) == false }.prefix(limit)
            let missing = theirs.entries.filter { ours.entries.contains($0) == false }.prefix(limit)
            return PBTTrace.ascii(
                "\(ours.name) apart: in the block alone \(Array(extra)), in the model alone \(Array(missing))"
            )
        }
    }

    /// Where the summaries of `block`, made from `facts`, differ from the
    /// model's.
    static func summaryFailures(_ facts: CrossCheckReference.Facts, _ block: CrossCheckReport) -> [String] {
        summaryFailures(summaries(of: block), modelled(facts, items: block.items))
    }

    /// Facts whose sides agree in everything compared, with the pairs left
    /// out of each kind: two functions' local `Pine` and `Quill` name each
    /// other, and so do two types under each of their keys in the index, so
    /// each edge and the cycle is stored twice on both sides.
    static func allAgreeing() -> CrossCheckFacts {
        var facts = CrossCheckTests.syntaxTwins()
        for (place, pair) in facts.syntaxCycles.enumerated() {
            facts.indexTypes += pair.map { type in
                CrossCheckSamples.indexType(type, usr: "s:\(type.typePath)\(place)", cycle: place + 1)
            }
            facts.typeEdges += [pair, pair.reversed()].map { ends in
                CrossCheckSamples.row(ends[0], ends[1], mask: CrossCheckSamples.plainMention)
            }
        }
        facts.syntaxPairs = [("Core", "Ext"), ("Core", "Core"), ("Core", "Swift"), ("Ext", "_Concurrency")]
            .map { CrossCheckSamples.pair($0, $1, facts: 1, conditional: 0) }
        facts.moduleEdges = [
            IndexModuleEdge(fromModule: "Core", toModule: "Ext", kind: .package, references: 1, files: 1)
        ]
        facts.moduleValues["Core"] = CrossCheckSamples.values(ceAll: 1, cePackage: 1, caDirect: 0, caTests: 0)
        facts.moduleValues["Ext"] = CrossCheckSamples.values(ceAll: 0, cePackage: 0, caDirect: 1, caTests: 0)
        return facts
    }

    /// Facts where a referrer agrees and no edge does. In the index `Ledger`
    /// names its own nested `Entry`, which is no edge; in the syntax a
    /// function's local `Ledger` names that `Entry`, by a `typealias`.
    static func nestedReferrer() -> CrossCheckFacts {
        let ledger = CrossCheckSamples.nominal("Core", "Ledger")
        let entry = CrossCheckSamples.nominal("Core", "Ledger.Entry")
        let local = CrossCheckSamples.local("Core", "Ledger", in: "Core.audit()")
        var facts = CrossCheckSamples.facts()
        facts.addBoth(ledger)
        facts.addBoth(entry)
        facts.addSyntax(local)
        facts.syntaxEdges = [CrossCheckSamples.edge(local, entry, kinds: ["stored_property"], aliasOnly: true)]
        facts.typeEdges = [
            CrossCheckSamples.row(ledger, entry, mask: [.sameTarget, .ownerTarget, .nested, .typeMention, .sitePlain])
        ]
        return facts
    }

    /// Facts whose module edges `index`, each a pair of targets, no file
    /// imports, so that each is a `reexport` item (`pluginTarget` for a
    /// plugin's); beside them, `Core` imports each of `conditional` under a
    /// condition, only in the syntax.
    static func explainedFacts(index: [(String, String)], conditional: [String]) -> CrossCheckFacts {
        var facts = CrossCheckSamples.facts()
        facts.moduleEdges = index.map { source, target in
            IndexModuleEdge(fromModule: source, toModule: target, kind: .package, references: nil, files: 0)
        }
        facts.syntaxPairs = conditional.map { CrossCheckSamples.pair("Core", $0, facts: 1, conditional: 1) }
        let reached = conditional.count
        facts.moduleValues["Core"] = CrossCheckSamples.values(ceAll: reached, cePackage: 0, caDirect: 0, caTests: 0)
        return facts
    }

    /// Facts where `Core`'s stored `ceAll` is 0 and the index's 2, and the
    /// one pair only the index has gives 1 of that: the other, to `Glibc`,
    /// is one both sides hold.
    static func halfExplainedFacts() -> CrossCheckFacts {
        var facts = explainedFacts(index: [("Core", "Ext")], conditional: [])
        facts.moduleEdges.append(
            IndexModuleEdge(fromModule: "Core", toModule: "Glibc", kind: .dependency, references: nil, files: 1)
        )
        facts.syntaxPairs.append(CrossCheckSamples.pair("Core", "Glibc", facts: 1, conditional: 0))
        return facts
    }

    /// Invariant: the block's `agreements` count, per family, the members
    /// both sides have, so that with the family's items they make up every
    /// member either side has; `excluded` counts the syntax pairs from a
    /// target to itself and to an implicit module; `counts` tallies the
    /// items of every kind M7b can give, in list order, zeros included, and
    /// `countsBySide` those of each kind, family and side that has some;
    /// a module value is classed only when the one-sided pairs that feed it
    /// give its whole difference and none is unclassified, and lists those
    /// pairs; and the two fixed lists are §6.4's and §6.6's.
    /// Why it holds: `CrossCheck` counts agreements by key after its merges
    /// and while it lists the items, and the report derives its tallies from
    /// them.
    /// Why it might not: no item shows an agreement, so one counted for each
    /// stored fact, or on both sides, goes unseen; a pair left out may be
    /// left uncounted; and a value may take another value's pairs, their
    /// number for their difference, or pairs that give only part of it.
    /// Oracle: reference (`CrossCheckShape`, from the words of §6.2 to §6.6);
    /// shares the adapter of the facts and the mask's bits, the spelling of
    /// part of §6.4's list (its header), and the block's own items where a
    /// tally or an explanation reads their kinds; planted defect:
    /// `zeroRowDetected`. Most agreed module pairs are ones no scan gives,
    /// to a toolchain module the index lists apart; the count treats them as
    /// any other, but the pairs a scan can give come too seldom alone for
    /// these runs to be sure of one.
    /// Tier: Strict (stop-ship).
    @Test(
        "the block's agreements, left-out pairs, tallies and explanations follow the two sides' sets",
        .timeLimit(PBTBudget.timeLimit)
    )
    func summariesFollowTheSets() async {
        let latch = FirstFailureLatch()
        let tally = AntecedentTally()
        await propertyCheck(count: PBTBudget.runs(Self.summaryRuns), input: CrossCheckFactsGen.drawn) { drawn in
            PBTTrace.note(drawn)
            for label in CrossCheckFactsGen.labels(of: drawn) {
                tally.fire(label)
            }
            let failures = Self.summaryFailures(drawn.reference, CrossCheck.make(drawn.facts))
            if Self.checkEmpty(failures) == false {
                PBTTrace.firstFailure(drawn, latch: latch, clauses: failures)
            }
        }
        tally.report()
        tally.requireFired(Self.summaryAntecedents, unlessFailed: latch, sourceLocation: #_sourceLocation)
    }

    @Test("the summaries of the Coupling fixture's T1 block are the shape model's")
    func fixtureSummaries() async throws {
        let facts = try await CrossCheckPBT.fixtureFacts()

        #expect(Self.checkEmpty(Self.summaryFailures(CrossCheckFactsGen.reference(facts), CrossCheck.make(facts))))
    }

    @Test("sides that agree in everything have no item, and an edge or a cycle stored twice on both agrees once")
    func allAgreeingFacts() {
        let facts = Self.allAgreeing()
        let block = CrossCheck.make(facts)
        let found = Self.summaries(of: block)

        #expect(block.items.isEmpty)
        #expect(Self.checkEmpty(Self.summaryFailures(CrossCheckFactsGen.reference(facts), block)))
        #expect(found[0].entries == ["modulePairs 1", "moduleValues 20", "edges 2", "referrers 2", "cycles 1"])
        #expect(found[2].entries == ["1 to itself, 2 to an implicit module"])
    }

    @Test("a referrer both sides hold agrees though its index row is no edge, as a type's to one nested in it is none")
    func nestedReferrerAgrees() {
        let facts = Self.nestedReferrer()
        let block = CrossCheck.make(facts)

        #expect(Self.checkEmpty(Self.summaryFailures(CrossCheckFactsGen.reference(facts), block)))
        #expect(block.items.map(\.family) == [.edges])
        #expect(Self.summaries(of: block)[0].entries.suffix(3) == ["edges 0", "referrers 1", "cycles 0"])
    }

    @Test("a value is explained by its own pairs, one side's less the other's, or by none when they give less")
    func valuesExplainedByHand() {
        let samples = [
            (
                facts: Self.explainedFacts(index: [("CoreTests", "Core"), ("Ext", "Core")], conditional: []),
                entry: #"Core caDirect classed ["Ext > Core index"]"#
            ),
            (
                facts: Self.explainedFacts(index: [("Core", "Ext")], conditional: ["Glibc", "Musl"]),
                entry: #"Core ceAll classed ["Core > Ext index", "Core > Glibc syntax", "Core > Musl syntax"]"#
            ),
            (
                facts: Self.explainedFacts(index: [("Core", "Ext"), ("Plug", "Core")], conditional: []),
                entry: #"Core instability classed ["Core > Ext index", "Plug > Core index"]"#
            ),
            (
                facts: Self.halfExplainedFacts(),
                entry: "Core ceAll unclassified []"
            )
        ]
        for (facts, entry) in samples {
            let block = CrossCheck.make(facts)

            #expect(Self.checkEmpty(Self.summaryFailures(CrossCheckFactsGen.reference(facts), block)))
            #expect(Self.summaries(of: block).flatMap(\.entries).contains(entry))
        }
    }

    @Test("a planted defect's summaries fail the shape model's: a kind, family and side with no item in countsBySide")
    func zeroRowDetected() {
        let facts = CrossCheckTests.importFacts(ceAll: 3)
        let block = CrossCheck.make(facts)
        let expected = Self.modelled(CrossCheckFactsGen.reference(facts), items: block.items)
        let planted = Self.summaries(of: block).map { summary in
            summary.name == "countsBySide"
                ? Summary(name: summary.name, entries: summary.entries + ["unclassified edges index 0"])
                : summary
        }

        #expect(Self.checkEmpty(Self.summaryFailures(Self.summaries(of: block), expected)))
        PlantedDefect.expectDetected("a zero row kept in countsBySide", sourceLocation: #_sourceLocation) {
            Self.checkEmpty(Self.summaryFailures(planted, expected))
        }
    }
}

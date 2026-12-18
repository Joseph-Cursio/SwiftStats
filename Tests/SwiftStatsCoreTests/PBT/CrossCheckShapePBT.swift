import PropertyBased
@testable import SwiftStatsCore
import Testing

/// The cross-check's block apart from its items' kinds (M7b design §6.6,
/// §6.7): its items, the counts beside them, each cycle's members and the
/// cycles it overlaps come in §6.7's order, whatever the order of the
/// facts. Facts are drawn by `CrossCheckFactsGen`, and the order is
/// `CrossCheckOrderKey`'s, written from §6.7's words. The property's check
/// also runs on the Coupling fixture's T1 facts and on hand-built facts;
/// `CrossCheckShapePBT+Kinds` has those that hold every kind.
/// `CrossCheckShapePBT+Fields` has the items' fields,
/// `CrossCheckShapePBT+Summaries` the counts and lists beside the items,
/// `CrossCheckShapePBT+NotCompared` the block of two sides not compared, and
/// `CrossCheckShapePBT+JSON` how a block is written and read.
@Suite("Cross-check: the block's shape", .tags(.pbt))
struct CrossCheckShapePBT {
    /// The order's base runs: the rarest required antecedent, an overlap
    /// group whose ends share no member, comes in 129 of
    /// `CrossCheckFactsGenTests`' 1,000 draws, so 300 runs miss it with
    /// chance `(1 - 0.129)^300`, about 1 × 10⁻¹⁸ (design D14's 10⁻⁶, which
    /// asks for 101); items of every family come in 132, two cycles tied on
    /// the first member and size in 157, and the rest in 381 or more.
    static let orderRuns = 300
    /// The antecedents the order must reach: items that their keys alone
    /// order, and past the first part, at a part NFC and code points order
    /// differently, and past a cycle's size; every family; and a cycle
    /// that overlaps several.
    static let orderAntecedents = CrossCheckFactsGen.itemOrderLabels

    /// What is wrong with the order of `keys`, the list `what`'s: empty when
    /// they come strictly ascending, or else the first two that don't, as
    /// `name` gives them.
    private static func disorder(_ keys: [CrossCheckOrderKey], _ what: String, name: (Int) -> String) -> [String] {
        guard let stray = keys.indices.dropFirst().first(where: { (keys[$0 - 1] < keys[$0]) == false }) else {
            return []
        }
        let how = keys[stray] < keys[stray - 1] ? "out of order" : "with equal keys"
        return [PBTTrace.ascii("\(what) \(how): \(name(stray - 1)), then \(name(stray))")]
    }

    /// What is wrong with the order of `cycle`'s members, of its overlapping
    /// cycles and of each of those's members. The members are read apart
    /// from the cycle, whose key sorts them itself.
    private static func cycleDisorder(_ cycle: CrossCheckItem.Cycle) -> [String] {
        let members = ([cycle.members] + cycle.overlapping).flatMap { members in
            disorder(members.map(CrossCheckOrderKey.init(endpoint:)), "cycle members") { "\(members[$0].parts)" }
        }
        return members + disorder(
            cycle.overlapping.map(CrossCheckOrderKey.init(cycle:)),
            "overlapping cycles"
        ) { place in
            "\(cycle.overlapping[place].map(\.parts))"
        }
    }

    /// What in `block` isn't in §6.7's order: its items, its `countsBySide`,
    /// and each cycle item's members and overlapping cycles.
    static func orderFailures(_ block: CrossCheckReport) -> [String] {
        let sides = block.countsBySide
        let items = disorder(block.items.map(CrossCheckOrderKey.init), "items") { place in
            CrossCheckListing(block.items[place]).description
        }
        let counts = disorder(sides.map(CrossCheckOrderKey.init(count:)), "countsBySide") { "\(sides[$0])" }
        return items + counts + block.items.flatMap { item in
            guard case .cycle(let cycle, _) = item.detail else {
                return [String]()
            }
            return cycleDisorder(cycle)
        }
    }

    /// Whether `failures`, what a check found wrong with a block, is empty;
    /// records an issue for each.
    static func checkEmpty(_ failures: [String]) -> Bool {
        for failure in failures {
            Issue.record(Comment(rawValue: failure))
        }
        return failures.isEmpty
    }

    /// Facts whose syntax side holds two cycles of two through one key, two
    /// functions' local `Bolt`s: one to `Cog`, one to `Dial`. With
    /// `swapped`, every list names `Dial`'s first.
    static func tiedCycleFacts(swapped: Bool) -> CrossCheckFacts {
        let pairs = [("Core.first()", "Cog"), ("Core.second()", "Dial")].map { function, path in
            [CrossCheckSamples.local("Core", "Bolt", in: function), CrossCheckSamples.nominal("Core", path)]
        }
        var facts = CrossCheckSamples.facts()
        for pair in swapped ? pairs.reversed() : pairs {
            pair.forEach { facts.addSyntax($0) }
            facts.syntaxEdges += [CrossCheckSamples.edge(pair[0], pair[1]), CrossCheckSamples.edge(pair[1], pair[0])]
            facts.syntaxCycles.append(swapped ? pair.reversed() : pair)
        }
        return facts
    }

    /// Facts whose syntax side holds two cycles through one key, two
    /// functions' local `Bolt`s, of ten members and of two: a size read as
    /// a text would put the ten first.
    static func sizedCycleFacts() -> CrossCheckFacts {
        var facts = CrossCheckSamples.facts()
        for (function, size) in [("Core.first()", 10), ("Core.second()", 2)] {
            let ring = [CrossCheckSamples.local("Core", "Bolt", in: function)]
                + (1..<size).map { CrossCheckSamples.nominal("Core", "Cog\(size).Tooth\($0)") }
            ring.forEach { facts.addSyntax($0) }
            facts.syntaxEdges += zip(ring, ring.dropFirst() + ring.prefix(1)).map { CrossCheckSamples.edge($0, $1) }
            facts.syntaxCycles.append(ring)
        }
        return facts
    }

    /// Invariant: the block made from shuffled facts lists its items
    /// strictly ascending by §6.7's key (family, kind in list order, side,
    /// the family's key, position), its `countsBySide` by kind, family and
    /// side, and each cycle's members and overlapping cycles by key.
    /// Why it holds: `CrossCheck` gives each item its ranks and its key and
    /// sorts by them, every comparison reading texts by their NFC, code
    /// points breaking a tie, and numbers by value; and a key is one item's
    /// alone within its family and side.
    /// Why it might not: a part left out, or read in another place or as
    /// another type, lets a dictionary's order or the facts' through; two
    /// cycles may share their first member and their size, or, stored twice,
    /// every key; and the members and the overlapping cycles are sorted
    /// apart from the items. No draw has a cycle of ten members or one
    /// stored twice: `cyclesBySizeAsNumber` and `twinCyclesKeepKeysApart`
    /// have them.
    /// Oracle: reference (`CrossCheckOrderKey`, from §6.7's words and the
    /// lists it points to); shares the item types, `NFC.precedes` and
    /// `CodePointOrder.precedes`, not the product's ranks, keys or
    /// comparator; planted defects: `reversedOrderDetected` and
    /// `equalKeysDetected`.
    /// Tier: Strict (stop-ship).
    @Test(
        "the block's items, counts by side, cycle members and overlapping cycles come in the stated order",
        .timeLimit(PBTBudget.timeLimit)
    )
    func itemsFollowTheStatedOrder() async {
        let latch = FirstFailureLatch()
        let tally = AntecedentTally()
        await propertyCheck(count: PBTBudget.runs(Self.orderRuns), input: CrossCheckFactsGen.drawn) { drawn in
            PBTTrace.note(drawn)
            for label in CrossCheckFactsGen.labels(of: drawn) {
                tally.fire(label)
            }
            let failures = Self.orderFailures(CrossCheck.make(drawn.shuffled))
            if Self.checkEmpty(failures) == false {
                // What was wrong too: without a tie-break a dictionary's order
                // decides, so the same facts may pass when they run again.
                PBTTrace.firstFailure(drawn, latch: latch, clauses: failures)
            }
        }
        tally.report()
        tally.requireFired(Self.orderAntecedents, unlessFailed: latch, sourceLocation: #_sourceLocation)
    }

    @Test("the Coupling fixture's T1 block, with items of every family, is in the stated order")
    func fixtureOrder() async throws {
        let block = CrossCheck.make(try await CrossCheckPBT.fixtureFacts())

        #expect(Self.checkEmpty(Self.orderFailures(block)))
        #expect(Set(block.items.map(\.family)) == Set(CrossCheckFamily.allCases))
    }

    @Test("Fable comes before Écho spelled in NFD, which code points put first, as an edge's source and as a referrer")
    func fableBeforeEchoByNFC() {
        let ledger = CrossCheckSamples.nominal("Core", "Ledger")
        let echo = "E\u{301}cho"
        let sources = [echo, "Fable"].map { CrossCheckSamples.nominal("Core", $0) }
        var facts = CrossCheckSamples.facts()
        for type in [ledger] + sources {
            facts.addBoth(type)
        }
        facts.typeEdges = sources.map { CrossCheckSamples.row($0, ledger, mask: CrossCheckSamples.plainMention) }
        let block = CrossCheck.make(facts)
        let named = block.items.compactMap { item in
            switch item.detail {
            case .indexEdge(let edge):
                edge.source.typePath
            case .indexReferrer(let referrer):
                referrer.source?.typePath
            default:
                nil
            }
        }

        #expect(CodePointOrder.precedes(echo, "Fable"))
        #expect(Self.checkEmpty(Self.orderFailures(block)))
        #expect(named == ["Fable", echo, "Fable", echo])
    }

    @Test("two cycles with one first member and size come by their other members, whichever the facts list first")
    func tiedCyclesKeepDrawnOrderFree() {
        for swapped in [false, true] {
            let block = CrossCheck.make(Self.tiedCycleFacts(swapped: swapped))
            var cycles: [[String]] = []
            for case .cycle(let cycle, _) in block.items.map(\.detail) {
                cycles.append(cycle.members.map(\.typePath))
            }

            #expect(Self.checkEmpty(Self.orderFailures(block)))
            #expect(cycles == [["Bolt", "Cog"], ["Bolt", "Dial"]])
        }
    }

    @Test("a cycle of two members comes before one of ten with the same first member: a size is a number")
    func cyclesBySizeAsNumber() {
        let block = CrossCheck.make(Self.sizedCycleFacts())
        var sizes: [Int] = []
        for case .cycle(let cycle, _) in block.items.map(\.detail) {
            sizes.append(cycle.members.count)
        }

        #expect(Self.checkEmpty(Self.orderFailures(block)))
        #expect(sizes == [2, 10])
    }

    @Test("two cycles with every key the same leave no two equal keys, among the items or the overlapping cycles")
    func twinCyclesKeepKeysApart() {
        for facts in [CrossCheckTests.syntaxTwins(), CrossCheckTests.overlappedTwins()] {
            #expect(Self.checkEmpty(Self.orderFailures(CrossCheck.make(facts))))
        }
    }

    @Test("a planted defect's block fails the stated order: one item listed twice")
    func equalKeysDetected() {
        let block = CrossCheck.make(CrossCheckTests.nestedCycleFacts(CrossCheckSamples.plainMention))
        let repeated = CrossCheckPBT.replacing(block, items: block.items.prefix(1) + block.items)
        let failures = Self.orderFailures(repeated)

        #expect(Self.checkEmpty(Self.orderFailures(block)))
        #expect(failures.count == 1 && failures.allSatisfy { $0.hasPrefix("items with equal keys") })
        PlantedDefect.expectDetected("one item listed twice", sourceLocation: #_sourceLocation) {
            Self.checkEmpty(failures)
        }
    }

    @Test("a planted defect's block fails the stated order: the items reversed")
    func reversedOrderDetected() {
        let block = CrossCheck.make(CrossCheckTests.nestedCycleFacts(CrossCheckSamples.plainMention))
        let reversed = CrossCheckPBT.replacing(block, items: block.items.reversed())

        #expect(Self.checkEmpty(Self.orderFailures(block)))
        #expect(block.items.count > 1 && reversed.countsBySide == block.countsBySide)
        PlantedDefect.expectDetected("the items reversed", sourceLocation: #_sourceLocation) {
            Self.checkEmpty(Self.orderFailures(reversed))
        }
    }
}

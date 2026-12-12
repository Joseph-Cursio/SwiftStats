import Foundation
import PropertyBased
@testable import SwiftStatsCore
import Testing

/// The store's v7 rows (M7b design §5.4, §7, §9.4): a drafted package's
/// scan (`SyntaxModuleGen`), saved and loaded, gives back its
/// `syntaxCoupling` block exactly, and the block is what its rows
/// normalize it to; and random `typeEdge` and `indexSystemModule` lists
/// (`IndexEdgeListGen`) attached to a T1 snapshot read back as
/// `IndexRows.normalized` puts them: write, read, normalize is the
/// identity. Examples and meta-tests feeding planted defects' reads to the
/// check are `+Examples`.
@Suite("Syntax coupling store: properties", .tags(.pbt))
struct SyntaxCouplingStorePBT {
    /// What a round trip compares.
    struct RoundTrip {
        /// The block saved.
        let block: SyntaxCouplingReport
        /// The block loaded, its cross-check put back.
        let storedBlock: SyntaxCouplingReport?
        /// The index lists saved, as the rows normalize them.
        let lists: IndexEdgeLists?
        /// The index lists loaded.
        let storedLists: IndexEdgeLists?
    }

    /// The base runs, the engine's 100: a round trip is total, so one
    /// failing input is enough, and every class is common (a cycle in at
    /// least 454 of the census seed's 1,000 drafts, the model's 2-cycles
    /// in `SyntaxDraftCycleCensusTests.census`, which a passing run's
    /// stored cycles equal; rows in 12 of 13 draws).
    static let runs = 100
    /// What the tally counts when a draft's block holds a cycle.
    static let withCycle = "a block with a cycle"
    /// When the lists hold an owner row and a container row.
    static let bothReferrers = "owner and container rows"
    /// When they hold a row with no first reference.
    static let unplacedRow = "a row with no first reference"

    /// The T1 snapshot the index lists are attached to.
    static func indexSnapshot() throws -> ScannedSnapshot {
        try IndexCarrySamples.held(try IndexCarrySamples.scan(git: IndexCarrySamples.clean, date: SnapshotHarness.date))
    }

    /// `snapshot`'s index block as its rows read it back.
    static func normalizedLists(_ snapshot: ScannedSnapshot) -> IndexEdgeLists? {
        snapshot.report.index.flatMap { IndexRows.normalized($0).edgeLists }
    }

    /// Saves `draft`'s scan and `index` with `lists` into `store`, and
    /// loads both back.
    static func roundTrip(
        _ draft: SyntaxModuleDraft,
        lists: IndexEdgeLists,
        index: ScannedSnapshot,
        in store: SnapshotStore
    ) throws -> RoundTrip {
        let made = try CouplingPackage(draft)
        defer { made.remove() }
        let scanned = try SnapshotHarness.scan(made.package, commit: "c1")
        let block = try #require(scanned.report.syntaxCoupling)
        let stored = try store.load(id: try store.save(scanned))
        let attached = try IndexCarryEdgesTests.with(options: IndexAdapter.options, edgeLists: lists, in: index)
        let storedIndex = try store.load(id: try store.save(attached))
        return RoundTrip(
            block: block,
            storedBlock: stored.syntaxCoupling?.report(crossCheck: block.crossCheck),
            lists: normalizedLists(attached),
            storedLists: storedIndex.index?.edgeLists
        )
    }

    /// Whether `trip`'s loaded block is its saved one and is what its rows
    /// normalize it to, and its loaded index lists are the saved ones as
    /// the rows normalize them, present. Records an issue per law that
    /// fails.
    static func checkRoundTrip(_ trip: RoundTrip) -> Bool {
        let normalized = try? SyntaxCouplingRows.normalized(trip.block)
        return FunctionIdentityPBT.holds(
            [
                (trip.storedBlock == trip.block, "reads the block back apart from what was saved"),
                (normalized == trip.block, "saves a block its rows don't normalize to"),
                (
                    trip.lists != nil && trip.storedLists == trip.lists,
                    "reads the index lists back apart from their normalized form"
                )
            ],
            subject: "the store's v7 rows"
        )
    }

    /// The classes a round trip falls in.
    static func labels(_ trip: RoundTrip, lists: IndexEdgeLists) -> [String] {
        let owners = lists.typeEdges.contains { $0.source != nil }
        let containers = lists.typeEdges.contains { $0.fromContainer != nil }
        return (trip.block.typeCycles.isEmpty ? [] : [withCycle]) + (owners && containers ? [bothReferrers] : [])
            + (lists.typeEdges.contains { $0.file == nil } ? [unplacedRow] : [])
    }

    /// Invariant: a drafted package's scan saved and loaded gives back its
    /// `syntaxCoupling` block, which its rows normalize to itself; random
    /// `typeEdge` and `indexSystemModule` lists saved on a T1 snapshot read
    /// back as `IndexRows.normalized` gives them.
    /// Why it holds: design §7 (a scan builds its block through the rows;
    /// the rows hold every field) and §5.4 (the order is total, ordinals
    /// follow it, `''` stands for no file).
    /// Why it might not: a field the rows drop, an order the read doesn't
    /// restore, a NULL read as `''`; drafted blocks reach cycles, groups,
    /// local and file-scoped types, and the lists reach both referrer
    /// kinds, every mask bit and unplaced rows.
    /// Oracle: round trip; planted defects: the edges read back reversed, a
    /// mask bit lost, a cycle lost (meta-test).
    /// Tier: Strict (stop-ship).
    @Test(
        "a drafted block and random index edge lists read back from the store as saved, normalized",
        .timeLimit(PBTBudget.timeLimit)
    )
    func rowsRoundTrip() async throws {
        let made = try TemporaryStore("SyntaxCouplingStorePBT")
        defer { made.remove() }
        let index = try Self.indexSnapshot()
        let latch = FirstFailureLatch()
        let tally = AntecedentTally()
        let input = zip(SyntaxModuleGen.drafted, IndexEdgeListGen.lists)
        await propertyCheck(count: PBTBudget.runs(Self.runs), input: input) { draft, lists in
            PBTTrace.note(draft)
            guard let trip = try? Self.roundTrip(draft, lists: lists, index: index, in: made.store) else {
                Issue.record("the drafted package or the lists couldn't be scanned, saved or loaded")
                return
            }
            Self.labels(trip, lists: lists).forEach(tally.fire)
            if Self.checkRoundTrip(trip) == false {
                PBTTrace.firstFailure(draft, latch: latch)
            }
        }
        tally.report()
        tally.requireFired(
            [Self.withCycle, Self.bothReferrers, Self.unplacedRow],
            unlessFailed: latch,
            sourceLocation: #_sourceLocation
        )
    }
}

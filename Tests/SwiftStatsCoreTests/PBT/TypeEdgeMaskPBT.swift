import Foundation
import PropertyBased
@testable import SwiftStatsCore
import Testing

/// Properties of the index's `typeEdge` rows (M7b design §5.1, §5.2,
/// §9.4), over edited copies of the M7 Index and the Coupling fixtures'
/// recordings (`IndexVariant`: reference occurrences dropped, or their
/// implicit role toggled), each read as a scan reads it
/// (`TypeEdgeVariantHarness`): each production type's same-module and
/// other-module referrers are its rows with `sameTarget` and with
/// `otherTarget`, and the cycles over the rows with `edge`, by a
/// reachability model numbered as design §4 says, are its `cycle`; and
/// every row and mask equals a model written from §5.2's words over the
/// same occurrences (`TypeEdgeMaskModel`), so a wrong referrer decision
/// can't move rows and counts together, and every mask keeps §5.2's rules
/// (`+Rules`). Each property has examples (`+Examples`) and meta-tests
/// feeding planted defects' rows to its check.
@Suite("Type edge mask: properties", .tags(.pbt))
struct TypeEdgeMaskPBT {
    /// The base runs of both properties, the engine's 100: a run walks an
    /// edited recording and makes its coupling (tens of milliseconds;
    /// each fixture's copy is made once per test). The rarest required
    /// class, an edit dropping or adding a row, fired in 15 to 21 of 100
    /// runs in four runs at step 9, so 100 runs miss it with chance about
    /// `(1 - 0.15)^100`, under 10⁻⁷ (design D14's 10⁻⁶); an edit moving a
    /// mask fired in 53 to 64; each fixture comes in half the runs.
    static let runs = 100
    /// What the tally counts when an edit leaves the rows' masks other
    /// than the unedited recording's.
    static let movedMask = "an edit moving a mask"
    /// What it counts when an edit drops or adds a row.
    static let movedRow = "an edit moving a row"

    /// The fixtures' harnesses, made once per test, removed after it.
    static func harnesses() throws -> [TypeEdgeVariantHarness] {
        try IndexVariant.fixtures.map(TypeEdgeVariantHarness.init)
    }

    /// Each of `nodes`' cycle number over `edges`, from the reachability
    /// model, not M7's `TypeCycles`: the components of two or more,
    /// numbered from 1, largest first, then by first member, each member
    /// keyed by its identity's parts and USR in code point order (§4).
    static func cycleNumbers(
        nodes: [String],
        edges: [String: Set<String>],
        ownership: TypeOwnership
    ) -> [String: Int] {
        let key = { (usr: String) in
            (ownership.types[SpelledName(usr)]?.identity ?? TypeIdentity.unknown).parts + [usr]
        }
        let precedes = { (lhs: String, rhs: String) in
            key(lhs).lexicographicallyPrecedes(key(rhs)) { first, second in
                first.unicodeScalars.lexicographicallyPrecedes(second.unicodeScalars)
            }
        }
        let pairs = edges.flatMap { source, targets in targets.map { (source, $0) } }
        let ordered = ReachabilityModel.components(nodes: nodes, edges: pairs)
            .map { $0.sorted(by: precedes) }
            .sorted { lhs, rhs in lhs.count != rhs.count ? lhs.count > rhs.count : precedes(lhs[0], rhs[0]) }
        var numbers: [String: Int] = [:]
        for (place, members) in ordered.enumerated() {
            for member in members {
                numbers[member] = place + 1
            }
        }
        return numbers
    }

    /// `row`'s place in §5.4's order, built here from its fields as the
    /// design lists them, not read from the product's `orderKey`, which
    /// the product also sorts by: `[toModule, toTypePath, toTypeFile,
    /// toUsr, fromKind, fromModule, fromTypePath, fromTypeFile, fromUsr,
    /// fromContainer]`, `fromKind` "0" for an owner and "1" for a
    /// container, absent parts empty.
    static func orderKey(_ row: TypeEdges.Row) -> [String] {
        let toParts = [row.toType.module, row.toType.typePath, row.toType.typeFile, row.toUsr]
        switch row.from {
        case let .owner(usr, identity):
            return toParts + ["0", identity.module, identity.typePath, identity.typeFile, usr, ""]

        case .container(let description):
            return toParts + ["1", "", "", "", "", description]
        }
    }

    /// Whether `rows` are strictly in §5.4's order (their order keys built
    /// here and compared by Unicode scalars), and each production type of
    /// `types` has as many same-module and other-module referrers as its
    /// rows with `sameTarget` and `otherTarget`, and the cycle number the
    /// reachability model gives it over the rows with `edge`. Records an
    /// issue per law naming the rows or types that break it.
    static func checkCounts(types: [IndexTypeRow], rows: [TypeEdges.Row], ownership: TypeOwnership) -> Bool {
        var same: [String: Int] = [:]
        var other: [String: Int] = [:]
        var edges: [String: Set<String>] = [:]
        for row in rows {
            same[row.toUsr, default: 0] += row.mask.contains(.sameTarget) ? 1 : 0
            other[row.toUsr, default: 0] += row.mask.contains(.otherTarget) ? 1 : 0
            if row.mask.contains(.edge), case let .owner(usr, _) = row.from {
                edges[usr, default: []].insert(row.toUsr)
            }
        }
        let cycles = Self.cycleNumbers(nodes: types.map(\.usr), edges: edges, ownership: ownership)
        let named = { (broken: [IndexTypeRow]) in broken.map { "\($0.typePath) (\($0.usr))" }.joined(separator: "; ") }
        let unordered = zip(rows, rows.dropFirst()).filter { pair in
            Self.orderKey(pair.0).lexicographicallyPrecedes(Self.orderKey(pair.1)) { first, second in
                first.unicodeScalars.lexicographicallyPrecedes(second.unicodeScalars)
            } == false
        }
        return FunctionIdentityPBT.holds(
            [
                (
                    unordered.isEmpty,
                    "lists rows out of §5.4's order: "
                        + unordered.map { "\(Self.orderKey($0.0)) before \(Self.orderKey($0.1))" }
                        .joined(separator: "; ")
                ),
                (
                    types.allSatisfy { $0.referrersSameModule == same[$0.usr] ?? 0 },
                    "counts same-module referrers apart from sameTarget rows: "
                        + named(types.filter { $0.referrersSameModule != same[$0.usr] ?? 0 })
                ),
                (
                    types.allSatisfy { $0.referrersOtherModules == other[$0.usr] ?? 0 },
                    "counts other-module referrers apart from otherTarget rows: "
                        + named(types.filter { $0.referrersOtherModules != other[$0.usr] ?? 0 })
                ),
                (
                    types.allSatisfy { $0.cycle == cycles[$0.usr] },
                    "numbers cycles apart from the edge rows': "
                        + named(types.filter { $0.cycle != cycles[$0.usr] })
                )
            ],
            subject: "the type edge rows"
        )
    }

    /// Whether `rows`, the product's, are `model`'s, each mask equal.
    /// Records an issue listing the rows only one has, and the rows whose
    /// masks differ.
    static func checkMasks(
        rows: [TypeEdgeMaskModel.Pair: TypeEdgeMask],
        model: [TypeEdgeMaskModel.Pair: TypeEdgeMask]
    ) -> Bool {
        let extra = rows.keys.filter { model[$0] == nil }.map(\.description).sorted()
        let missing = model.keys.filter { rows[$0] == nil }.map(\.description).sorted()
        let differing = rows.compactMap { pair, mask -> String? in
            guard let modelled = model[pair], modelled != mask else {
                return nil
            }
            return "\(pair): \(mask.names) against \(modelled.names)"
        }
        .sorted()
        return FunctionIdentityPBT.holds(
            [
                (extra.isEmpty && missing.isEmpty, "lists rows [\(extra.joined(separator: "; "))] the model hasn't, "
                    + "and not [\(missing.joined(separator: "; "))]"),
                (differing.isEmpty, "gives masks apart from the model's: \(differing.joined(separator: "; "))")
            ],
            subject: "the type edge masks"
        )
    }

    /// The classes a variant's rows fall in against the unedited rows.
    static func labels(
        _ rows: [TypeEdgeMaskModel.Pair: TypeEdgeMask],
        base: [TypeEdgeMaskModel.Pair: TypeEdgeMask]
    ) -> [String] {
        let moved = rows.contains { pair, mask in base[pair].map { $0 != mask } ?? false }
        let rowMoved = Set(rows.keys) != Set(base.keys)
        return (moved ? [movedMask] : []) + (rowMoved ? [movedRow] : [])
    }

    /// Invariant: the rows are strictly in §5.4's order; each production
    /// type's `referrersSameModule` and `referrersOtherModules` are its
    /// rows with `sameTarget` and with `otherTarget`, and the reachability
    /// model's cycles over the rows with `edge`, numbered as §4 says, give
    /// each its `cycle` (not M7's `TypeCycles`, which made the number).
    /// Why it holds: design §5.1 (the rows are exactly the fan-in sets'
    /// members, edge pairs all owner referrers) and §5.4 (the order is
    /// total, so no two rows tie).
    /// Why it might not: a referrer counted but given no row, or a row
    /// whose `edge` bit disagrees with M7's edge condition; dropped and
    /// implicit-toggled references move both.
    /// Oracle: postconditions, the order key built from the rows' fields;
    /// planted defects: a row dropped, `otherTarget` on every row, two
    /// rows swapped (meta-test), and step 9's dropped `CodePointOrder`
    /// tie-break and swapped referrer-kind markers.
    /// Tier: Strict (stop-ship).
    @Test(
        "rows are in §5.4's order, each type's referrer counts its sameTarget and otherTarget rows, its cycle theirs",
        .timeLimit(PBTBudget.timeLimit)
    )
    func countsFollowRows() async throws {
        let harnesses = try Self.harnesses()
        defer { harnesses.forEach { $0.remove() } }
        let bases = try harnesses.map { TypeEdgeMaskModel.rows(try $0.run($0.source).coupling.typeEdges) }
        let latch = FirstFailureLatch()
        let tally = AntecedentTally()
        await propertyCheck(count: PBTBudget.runs(Self.runs), input: IndexVariant.drawn) { variant in
            PBTTrace.note(variant)
            let harness = harnesses[variant.fixture]
            guard let run = try? harness.run(variant.applied(to: harness.source)) else {
                Issue.record("the edited recording couldn't be walked")
                return
            }
            let rows = TypeEdgeMaskModel.rows(run.coupling.typeEdges)
            Self.labels(rows, base: bases[variant.fixture]).forEach(tally.fire)
            let checked = Self.checkCounts(
                types: run.coupling.types,
                rows: run.coupling.typeEdges.rows,
                ownership: run.input.ownership
            )
            if checked == false {
                PBTTrace.firstFailure(variant, latch: latch)
            }
        }
        tally.report()
        tally.requireFired([Self.movedMask, Self.movedRow], unlessFailed: latch, sourceLocation: #_sourceLocation)
    }

    /// Invariant: the rows are exactly the model's (referenced USR,
    /// referrer) pairs, and each row's mask is the model's OR over the
    /// pair's references and keeps §5.2's rules: a type mention exactly with
    /// a site, no reserved bit, the container's target, what a reference is,
    /// the owner's target on an owner's row alone, never nested and an edge,
    /// a foreign plain site only with a reference abroad, and an owner's
    /// plain site only with one at home.
    /// Why it holds: design §5.2's table, read independently
    /// (`TypeEdgeMaskModel`): placement bits from the container's and the
    /// owner's targets, `nested` either way by type paths, `edge` for a
    /// production owner not nested, then implicit, type mention with its
    /// site, enum case member, other member.
    /// Why it might not: the model reuses the resolver's containers and
    /// the classifier's sites, so a defect there moves both, which is what
    /// the rules are beside it for; the rule order (implicit before mention
    /// before member), placement on container rows and the nesting test are
    /// the model's own.
    /// Oracle: model, and postconditions (`checkRules`); planted defects:
    /// the `nested` bit dropped, a mention classed before the implicit role,
    /// placement bits on a container row, and the rules' six (meta-tests),
    /// and step 9's calibration.
    /// Tier: Strict (stop-ship).
    @Test(
        "every type edge row and mask equals a model written from §5.2's words over the same occurrences",
        .timeLimit(PBTBudget.timeLimit)
    )
    func maskMatchesModel() async throws {
        let harnesses = try Self.harnesses()
        defer { harnesses.forEach { $0.remove() } }
        let bases = try harnesses.map { TypeEdgeMaskModel.rows(try $0.run($0.source).coupling.typeEdges) }
        let latch = FirstFailureLatch()
        let tally = AntecedentTally()
        await propertyCheck(count: PBTBudget.runs(Self.runs), input: IndexVariant.drawn) { variant in
            PBTTrace.note(variant)
            let harness = harnesses[variant.fixture]
            guard let run = try? harness.run(variant.applied(to: harness.source)) else {
                Issue.record("the edited recording couldn't be walked")
                return
            }
            let rows = TypeEdgeMaskModel.rows(run.coupling.typeEdges)
            Self.labels(rows, base: bases[variant.fixture]).forEach(tally.fire)
            let isModels = Self.checkMasks(rows: rows, model: TypeEdgeMaskModel.masks(run.input))
            let keepsRules = Self.checkRules(rows: run.coupling.typeEdges.rows)
            if isModels == false || keepsRules == false {
                PBTTrace.firstFailure(variant, latch: latch)
            }
        }
        tally.report()
        tally.requireFired([Self.movedMask, Self.movedRow], unlessFailed: latch, sourceLocation: #_sourceLocation)
    }
}

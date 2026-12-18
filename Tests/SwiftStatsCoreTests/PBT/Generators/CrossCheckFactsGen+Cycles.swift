//
//  CrossCheckFactsGen+Cycles.swift
//  SwiftStatsCoreTests
//
//  The cycles `CrossCheckFactsGen` draws as a shape (M7b, design §6.2.5,
//  §6.3.1, §6.7), which its drawn edges almost never give. They have types
//  of their own, which no other draw names, so no drawn edge joins two of
//  them. At most one shape is drawn:
//  - **A shared key.** Two free functions each hold a local `Bolt` in a
//    cycle with other locals: the first with `Zed`, the second with
//    `Text.Yak`, and sometimes with `Zoo` too. Both cycles' first member is
//    the key `Bolt`, so their sizes order them, and then every member. The
//    larger one's members come first, so its size alone puts it second.
//    Sometimes a `Bolt` that isn't local is in a cycle with `Num.Nut`, on
//    both sides or in the index only. One overlap group then holds every
//    cycle, and under the one key their edges make one component of them
//    all, which the shared key waives.
//  - **A stale syntax cycle,** `Text.Yak` and `Zoo`, of which one edge is
//    stored: the others ran through a type that joined no record.
//  - **A chain.** An index cycle of `Axle`, `Bolt` and `Num.Nut`, whose
//    edges the index infers, a syntax one of `Num.Nut` and `Cog`, named
//    only through typealiases, an index one of `Cog` and `Frame`, and a
//    syntax one of `Frame` and a name in NFD. One overlap group holds all
//    four, and each end of it shares no member with the other side's
//    farther cycle. The larger of the index's comes first by its first
//    member, though its size would put it second; and NFC and code points
//    order the last one's members differently.
//  - **A one-sided member.** The stale cycle beside an index cycle of
//    `Text.Yak` and `Num.Nut`, and the syntax side has no `Num.Nut`.
//
//  A scan of source gives each of them. The chain is plain code. Two
//  functions with such locals compile, and SwiftCodeMetrics stores each
//  function's cycle. The two stale shapes need a block `#if` leaves out and
//  Swift doesn't parse, where a macro's closure declares the type that joins
//  nothing. The one-sided
//  member also needs extensions of `String` and `Int` by typealiases `Text`
//  and `Num`: the index keeps that spelling, SwiftCodeMetrics doesn't, and a
//  local `enum Text` has it too. Left out here are the container rows such a
//  scan has from each function to its locals, and SwiftCodeMetrics' own
//  `String.Yak` and `Int.Nut`, which share no key with these cycles. The
//  labels are in `CrossCheckFactsGen+CycleLabels`.
//

import PropertyBased
@testable import SwiftStatsCore

extension CrossCheckFactsGen {
    /// Which cycles are added.
    enum CycleForm: String, Sendable {
        /// None.
        case absent
        /// Two index cycles and two syntax cycles, each sharing a member
        /// with the next.
        case chain
        /// Two syntax cycles through one shared key.
        case sharedKey
        /// A stale syntax cycle.
        case stale
        /// A stale syntax cycle beside an index cycle with a member the
        /// syntax side doesn't hold.
        case oneSided
    }

    /// The cycle of the `Bolt` that isn't local, with `Num.Nut`.
    enum OuterCycle: String, Sendable {
        /// Neither type is there.
        case absent
        /// On both sides, so it matches.
        case bothSides
        /// In the index only: the syntax side lacks `Num.Nut`'s edge.
        case indexOnly
    }

    /// One draw of the added cycles.
    struct CycleShape: Sendable, CustomStringConvertible {
        /// Which cycles.
        let form: CycleForm
        /// Whether the second function's cycle has `Zoo` too.
        let larger: Bool
        /// The other `Bolt`'s cycle.
        let outer: OuterCycle
        /// Whether the two functions are in a block `#if` leaves out, so
        /// that the index has none of their types.
        let underIf: Bool

        /// The shape, as an input's description prints it.
        var description: String {
            form == .sharedKey
                ? "cycles \(form.rawValue), three members \(larger), outer \(outer.rawValue), left out \(underIf)"
                : "cycles \(form.rawValue)"
        }

        /// The edges both sides hold, by their ends' places in the pool.
        private var agreed: [(source: Int, target: Int)] {
            guard form == .sharedKey, outer != .absent else {
                return []
            }
            return [(boltPlace, nutPlace)] + (outer == .bothSides ? [(nutPlace, boltPlace)] : [])
        }

        /// The syntax edges the index doesn't hold.
        private var syntaxOnly: [(source: Int, target: Int)] {
            switch form {
            case .absent:
                []
            case .sharedKey:
                [
                    (firstBoltPlace, zedPlace), (zedPlace, firstBoltPlace),
                    (secondBoltPlace, yakPlace), (yakPlace, secondBoltPlace)
                ] + (larger ? [(secondBoltPlace, zooPlace), (zooPlace, secondBoltPlace)] : [])
            case .chain:
                [(nutPlace, cogPlace), (cogPlace, nutPlace), (framePlace, eclatPlace), (eclatPlace, framePlace)]
            case .stale, .oneSided:
                [(zooPlace, yakPlace)]
            }
        }

        /// The shape's syntax edges, stored properties, a chain's only
        /// through typealiases.
        var edges: [EdgeDraw] {
            (agreed + syntaxOnly).map { source, target in
                EdgeDraw(
                    source: source,
                    target: target,
                    kind: "stored_property",
                    aliasOnly: form == .chain,
                    detail: .plain
                )
            }
        }

        /// The shape's index rows: plain mentions, and only a member used
        /// where the syntax side has no edge.
        var rows: [RowDraw] {
            switch form {
            case .sharedKey:
                agreed.map { plainRow(from: $0.source, into: $0.target) } + (outer == .indexOnly ? [
                    ownRow(from: nutPlace, to: boltPlace, reference: .member, sameTarget: true)
                ] : [])
            case .chain:
                [
                    (axlePlace, boltPlace), (boltPlace, nutPlace), (nutPlace, axlePlace),
                    (cogPlace, framePlace), (framePlace, cogPlace)
                ].map { ownRow(from: $0, to: $1, reference: .member, sameTarget: true) }
            case .oneSided:
                [plainRow(from: yakPlace, into: nutPlace), plainRow(from: nutPlace, into: yakPlace)]
            case .absent, .stale:
                []
            }
        }

        /// The draws of `cycleTypes`: on the syntax side when an edge of the
        /// shape names it, and with one USR when a row does, or when it is
        /// a local type Swift compiles; a chain's types are on both sides.
        var types: [TypeDraw] {
            let named = Set(edges.flatMap { [$0.source, $0.target] })
            let indexed = Set(rows.flatMap { [$0.source, $0.target] })
            let leftOut = form == .stale || form == .oneSided || underIf
            return cycleTypes.indices.map { drawnTypes.count + $0 }.map { place in
                let isLocal = pool[place].localTo.isEmpty == false
                let chained = form == .chain && (named.contains(place) || indexed.contains(place))
                let compiled = named.contains(place) && isLocal && leftOut == false
                return TypeDraw(
                    onSyntax: named.contains(place) || chained,
                    usrs: indexed.contains(place) || compiled || chained ? 1 : 0,
                    underIf: isLocal && leftOut
                )
            }
        }
    }

    /// The first function holding a `Bolt`, and the second.
    static let ringFunctions = (first: "Core.ring()", second: "Core.rung()")
    /// The cycles' types: `Bolt` and `Num.Nut`, the first function's `Bolt`
    /// and `Zed`, and the second's `Bolt`, `Text.Yak` and `Zoo`; and the
    /// chain's own.
    static let cycleTypes = [
        CrossCheckSamples.nominal("Core", "Bolt"),
        CrossCheckSamples.nominal("Core", "Num.Nut"),
        CrossCheckSamples.local("Core", "Bolt", in: ringFunctions.first),
        CrossCheckSamples.local("Core", "Zed", in: ringFunctions.first),
        CrossCheckSamples.local("Core", "Bolt", in: ringFunctions.second),
        CrossCheckSamples.local("Core", "Text.Yak", in: ringFunctions.second),
        CrossCheckSamples.local("Core", "Zoo", in: ringFunctions.second),
        CrossCheckSamples.nominal("Core", "Axle"),
        CrossCheckSamples.nominal("Core", "Cog"),
        CrossCheckSamples.nominal("Core", "Frame"),
        CrossCheckSamples.nominal("Core", "E\u{301}clat")
    ]
    /// Their places in the pool, after `drawnTypes`.
    static let boltPlace = drawnTypes.count
    static let nutPlace = boltPlace + 1
    static let firstBoltPlace = nutPlace + 1
    static let zedPlace = firstBoltPlace + 1
    static let secondBoltPlace = zedPlace + 1
    static let yakPlace = secondBoltPlace + 1
    static let zooPlace = yakPlace + 1
    static let axlePlace = zooPlace + 1
    static let cogPlace = axlePlace + 1
    static let framePlace = cogPlace + 1
    static let eclatPlace = framePlace + 1
    /// Where their records are: one file, a line each.
    static let cycleRecords = Dictionary(uniqueKeysWithValues: cycleTypes.indices.map { number in
        (drawnTypes.count + number, (file: "Ring.swift", lines: (number + 1)...(number + 1)))
    })

    /// How many of fifty draws add no cycle.
    static let noCycleWeight = 22
    /// How many add a chain, which must come in 68 of 1,000 draws too.
    static let chainWeight = 6
    /// How many add two through a shared key. Half of them give each of the
    /// second cycle's sizes, and two in five the outer cycle on both sides,
    /// or in the index only; each of the four must come in 68 of 1,000 draws
    /// for 300 runs (design D14 with a margin of a half).
    static let sharedKeyWeight = 15
    /// How many add a stale cycle alone.
    static let staleWeight = 4
    /// How many add one beside a one-sided member.
    static let oneSidedWeight = 3
    /// The forms, each as often as its weight.
    static let cycleForms = Array(repeating: CycleForm.absent, count: noCycleWeight)
        + Array(repeating: .chain, count: chainWeight)
        + Array(repeating: .sharedKey, count: sharedKeyWeight)
        + Array(repeating: .stale, count: staleWeight)
        + Array(repeating: .oneSided, count: oneSidedWeight)
    /// The outer cycles, weighted away from none.
    static let outerCycles: [OuterCycle] = [.absent, .bothSides, .bothSides, .indexOnly, .indexOnly]

    /// A drawn shape.
    static let cycleShape = zip(
        Pick.element(of: cycleForms),
        Gen.bool(),
        Pick.element(of: outerCycles),
        Gen.bool(ifConfigRate)
    )
    .map { form, larger, outer, underIf in
        CycleShape(form: form, larger: larger, outer: outer, underIf: underIf)
    }

    /// Adds to `facts`, whose cycles are its edges' SCCs, the two functions,
    /// whatever the shape, and `shape`'s stale cycle.
    static func place(_ shape: CycleShape, in facts: inout CrossCheckFacts) {
        for function in [ringFunctions.first, ringFunctions.second] {
            facts.functionTypes[function] = CrossCheckFacts.FunctionType(module: "Core", typePath: nil, typeFile: nil)
        }
        if shape.form == .stale || shape.form == .oneSided {
            facts.syntaxCycles.append([pool[yakPlace], pool[zooPlace]])
        }
    }
}

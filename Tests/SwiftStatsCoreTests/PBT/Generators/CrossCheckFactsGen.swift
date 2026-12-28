//
//  CrossCheckFactsGen.swift
//  SwiftStatsCoreTests
//
//  Cross-check facts for `CrossCheckPBT` (M7b, design §9.4): a small
//  package of two production targets (`Core`, `Ext`), a plugin (`Plug`)
//  and a test target (`CoreTests`), over a fixed pool of types chosen so
//  every rule has something to read: `Core.Outer`, `Core.Outer.Inner` and
//  the private, so file-scoped, `Core.Outer.Hidden` share a nesting
//  family; two local `Core.Collector`s in functions of
//  `Alpha` and `Beta` share a key, and a local `Core.Scratch` sits in a
//  free function; five more local types reach rule 13's owner steps
//  (`CrossCheckFactsGen+Pairs`); `Core.Array` is an extension group;
//  `Plug.Probe` is a plugin type and `CoreTests.Helper` a test type. Each
//  type is drawn on the syntax side or not and with zero, one or two USRs
//  (never for a test type or a group); syntax edges, `typeEdge` rows with
//  random masks from reference classes (sometimes with `implicit` OR-ed in)
//  and scope bits, syntax import pairs, index module edges and system
//  modules are drawn from small pools, so both sides often hold the same
//  member; sometimes `Outer` names a type through a `typealias` edge and
//  `Outer.Inner` names the same type (rule 25's enclosing alias), and
//  sometimes `Core.Alpha` and `Ext.Delta` name each other in the index
//  (a cross-module index cycle, so `crossModuleCycle` comes often enough
//  for 1,000 runs beside the cases above); sometimes `Ext.Echo` names
//  `Ext.Delta` only as an attribute while `Delta` names `Echo` on both
//  sides (rule 16 in a cycle); and sometimes a local type has a
//  syntax edge to a drawn type while its owner, or `Alpha` for `Scratch`,
//  has an index row to it with a drawn reference class and drawn target
//  bits (rule 13, `localTypePlacement`, on either side, rule 11 before
//  it, and the free function's local that explains nothing); and
//  sometimes the two `Collector`s name one type, so a syntax edge merges
//  under their key, sometimes on both sides. Some types are there for their
//  names (`CrossCheckFactsGen+Names`), and the records of some start on one
//  line (`CrossCheckFactsGen+Crowding`). Some cycles are drawn whole, over types
//  of their own (`CrossCheckFactsGen+Cycles`), and so are the local types
//  whose owner is easily mistaken (`CrossCheckFactsGen+Owners`). Sometimes
//  `CoreTests.Helper` names a second test type
//  (`CrossCheckFactsGen+TestEdges`). Rows and
//  syntax edges are placed, and a row sometimes
//  has a twin of its pair elsewhere (`CrossCheckFactsGen+Positions`); the
//  reference classes, and a second one sometimes OR-ed into a row's, are
//  in `CrossCheckFactsGen+Masks`. Imports include
//  `SwiftShims`, a module the toolchain implies, and each module left out of
//  the comparison (`CrossCheckFactsGen+PairLabels`). The module values are the
//  syntax pairs' counts, each sometimes one more
//  (`CrossCheckFactsGen+Values`); type records sit at
//  each syntax type's line, sometimes under an `#if`, and an extension
//  record of `Beta` holds `Spark`'s; syntax cycles are the syntax edges'
//  SCCs, with a stale one when its shape is drawn, and index cycles the
//  `edge` rows' SCCs by key, as the builders
//  compute them. The engine has no `flatMap`, so everything,
//  the shuffle's keys included, is drawn up front and the draw built in
//  one `map` (`CrossCheckFactsGen+Facts`). The shuffle's keys come from one
//  drawn seed, through SplitMix64's mixing step: one draw where 64 cost
//  about a tenth of a property's time.
//

import PropertyBased
@testable import SwiftStatsCore
import Testing

/// Generators of cross-check facts, for the product and the reference.
enum CrossCheckFactsGen {
    /// One drawn `typeEdge` row, before it is checked against the types.
    struct RowDraw: Sendable {
        /// The referenced type, an index into the pool.
        let target: Int
        /// The owner, an index into the pool; the pool's size for a
        /// container.
        let source: Int
        /// Its reference class.
        let reference: MaskClass
        /// Whether it is in the referenced type's target.
        let sameTarget: Bool
        /// Whether it is in the owner's target.
        let ownerTarget: Bool
        /// Whether it is in a third target.
        let foreignTarget: Bool
        /// Whether it is between nested types.
        let nested: Bool
        /// Whether `implicit` is OR-ed into its class's bits, so that
        /// `implicit` sits beside another reference class.
        let alsoImplicit: Bool
        /// What is OR-ed into its class's bits and its scope.
        let mix: MaskMix
        /// Where its first reference is, and its twin's, if any.
        let places: RowPlaces
    }

    /// One drawn syntax edge, before it is checked against the types.
    struct EdgeDraw: Sendable {
        /// Its source, an index into the pool.
        let source: Int
        /// Its target, an index into the pool.
        let target: Int
        /// Its edge kind.
        let kind: String
        /// Whether it is spelled only through a typealias.
        let aliasOnly: Bool
        /// Its references and first position.
        let detail: EdgeDetail
    }

    /// One drawn module pair or module edge.
    struct PairDraw: Sendable {
        /// The importing target.
        let source: String
        /// The imported module.
        let target: String
        /// Its import facts, or its files for a module edge.
        let count: Int
        /// Its conditional import facts, at most `count`.
        let conditional: Int
    }

    /// The package's targets.
    static let targets = [
        CrossCheckFacts.Target(name: "Core", isTest: false, isPlugin: false),
        CrossCheckFacts.Target(name: "CoreTests", isTest: true, isPlugin: false),
        CrossCheckFacts.Target(name: "Ext", isTest: false, isPlugin: false),
        CrossCheckFacts.Target(name: "Plug", isTest: false, isPlugin: true)
    ]

    /// The type pool. The two `Collector`s share a key; `Array` is a group;
    /// `Scratch` is local to a free function; `Nest`, `Leaf`, `Tucked`,
    /// `Seed` and `Spark` are local to a nested function, a local type's
    /// method, a file-scoped type's method, a stored property's initial
    /// value and an extension's static stored property's initial value. The
    /// last ones are there for their names (`namedTypes`), for a line that
    /// several type records share (`crowdedTypes`) and for a second spelling
    /// of a name (`respelledTypes`).
    static let drawnTypes = [
        CrossCheckSamples.nominal("Core", "Alpha"),
        CrossCheckSamples.nominal("Core", "Beta"),
        CrossCheckSamples.nominal("Core", "Outer"),
        CrossCheckSamples.nominal("Core", "Outer.Inner"),
        CrossCheckSamples.fileScoped("Core", "Outer.Hidden", file: "Outer.swift"),
        CrossCheckSamples.nominal("Ext", "Delta"),
        CrossCheckSamples.nominal("Ext", "Echo"),
        CrossCheckSamples.nominal("Plug", "Probe"),
        CrossCheckSamples.nominal("CoreTests", "Helper"),
        CrossCheckSamples.local("Core", "Collector", in: "Core.Alpha.make()"),
        CrossCheckSamples.local("Core", "Collector", in: "Core.Beta.make()"),
        CrossCheckSamples.group("Core", "Array"),
        CrossCheckSamples.local("Core", "Scratch", in: "Core.helper()"),
        CrossCheckSamples.local("Ext", "Nest", in: nestRecord),
        CrossCheckSamples.local("Core", "Leaf", in: leafRecord),
        CrossCheckSamples.local("Core", "Tucked", in: tuckedRecord),
        CrossCheckSamples.local("Core", "Seed", in: seedContext),
        CrossCheckSamples.local("Core", "Spark", in: sparkContext)
    ] + namedTypes + crowdedTypes + respelledTypes
    /// Every type: those drawn into edges and rows, then the cycles' own and
    /// the owners', which only their shapes name (`CrossCheckFactsGen+Cycles`,
    /// `CrossCheckFactsGen+Owners`), and the second test type, which only the
    /// test edge names (`CrossCheckFactsGen+TestEdges`).
    static let pool = drawnTypes + cycleTypes + ownerTypes + testTypes

    /// Two USRs, which makes a key shared.
    static let sharedUSRs = 2
    /// How many times one USR is listed among the counts.
    static let oneUSRWeight = 8
    /// How many USRs a type may have, weighted towards one.
    static let usrCounts = [0] + Array(repeating: 1, count: oneUSRWeight) + [sharedUSRs]
    /// How often a type is on the syntax side.
    static let syntaxRate: Float = 0.9
    /// How often the second `Collector` is drawn when neither the shared pair
    /// nor `Crowding.apart` asks for it; with the first it shares a key.
    static let secondCollectorRate: Float = 0.25
    /// The second `Collector`'s place in the pool.
    static let secondCollector = 10
    /// `Outer`'s and `Outer.Inner`'s places in the pool: the enclosing
    /// alias's source and the source it explains.
    static let aliasSources = (outer: 2, inner: 3)
    /// How often `Outer` has a `typealias` edge to a drawn type and
    /// `Outer.Inner` an edge to the same type.
    static let aliasPairRate: Float = 0.2
    /// `Alpha`'s and `Delta`'s places in the pool: the cross-module pair.
    static let cyclePair = (core: 0, ext: 5)
    /// How often `Alpha` and `Delta` have index rows naming each other.
    static let cyclePairRate: Float = 0.06
    /// How often `Delta` and `Echo` close an attribute's cycle
    /// (`attributeCycleEdge`, `attributeCycleRows`).
    static let attributeCycleRate: Float = 0.1
    /// `Beta`'s place in the pool.
    static let betaPlace = 1
    /// The first `Collector`'s place in the pool.
    static let firstCollector = 9
    /// `Scratch`'s place in the pool.
    static let scratchPlace = 12
    /// The syntax edges' kinds.
    static let edgeKinds = ["stored_property", "body", "constraint", "typealias"]
    /// How often a syntax edge is spelled only through a typealias.
    static let aliasRate: Float = 0.15
    /// How many syntax edges, `typeEdge` rows, pairs and module edges are
    /// drawn, before the ones the types don't allow are left out.
    static let edgeCount = 0...8
    /// How many `typeEdge` rows are drawn.
    static let rowCount = 0...12
    /// How many syntax pairs and module edges are drawn.
    static let pairCount = 0...5
    /// How often a row is in the referenced type's target.
    static let sameTargetRate: Float = 0.7
    /// How often a row is in its owner's target.
    static let ownerTargetRate: Float = 0.8
    /// How often a row is in a third target.
    static let foreignTargetRate: Float = 0.45
    /// How often a row is between nested types.
    static let nestedRate: Float = 0.1
    /// How often a row ORs `implicit` into its class's bits.
    static let alsoImplicitRate: Float = 0.25
    /// A drawn pair's facts or module edge's files.
    static let countRange = 0...2
    /// How often a type record is under an `#if`.
    static let ifConfigRate: Float = 0.15
    /// Importing modules, the production targets twice.
    static let pairSources = ["Core", "Core", "Ext", "Ext", "Plug", "CoreTests"]
    /// How many times no conditional fact is listed among the counts.
    static let unconditionalWeight = 4
    /// How many of a pair's facts are conditional: none, mostly; a value
    /// past its facts reads as all of them.
    static let conditionalCounts = Array(repeating: 0, count: unconditionalWeight) + Array(1...countRange.upperBound)
    /// Imported modules: targets, system modules, an implicit module, a
    /// module the toolchain implies, a re-exported library, the other two
    /// implicit modules and a target with no Swift source. Index edges to the
    /// toolchain's modules are synthetic (`CrossCheckFactsGen+PairLabels`).
    static let pairTargets = [
        "Core", "Ext", "Foundation", "Darwin", "Glibc", "Swift", "SwiftShims", "coupling_base", "_Concurrency",
        "_StringProcessing", unscannedTarget
    ]
    /// The system modules a target may have an `indexSystemModule` row for.
    static let systemPairs = [
        ("Core", "Foundation"), ("Core", "Darwin"), ("Core", "Glibc"),
        ("Ext", "Foundation"), ("Ext", "Darwin"), ("Ext", "Glibc")
    ]
    /// How often a system module row is there.
    static let systemRate: Float = 0.4
    /// The shuffle's keys, one per list position.
    static let shuffleKeys = 64

    /// A drawn syntax edge.
    static let edgeDraw = zip(
        Gen<Int>.value(in: drawnTypes.indices),
        Gen<Int>.value(in: drawnTypes.indices),
        Pick.element(of: edgeKinds),
        Gen.bool(aliasRate),
        edgeDetail
    )
    .map { source, target, kind, aliasOnly, detail in
        EdgeDraw(source: source, target: target, kind: kind, aliasOnly: aliasOnly, detail: detail)
    }

    /// A drawn `typeEdge` row.
    static let rowDraw = zip(
        Gen<Int>.value(in: drawnTypes.indices),
        Gen<Int>.value(in: 0...drawnTypes.count),
        Pick.element(of: MaskClass.allCases),
        Gen.bool(sameTargetRate),
        Gen.bool(ownerTargetRate),
        Gen.bool(foreignTargetRate),
        Gen.bool(nestedRate),
        Gen.bool(alsoImplicitRate),
        maskMix,
        rowPlaces
    )
    .map { target, source, reference, same, owner, foreign, nested, alsoImplicit, mix, places in
        RowDraw(
            target: target,
            source: source == drawnTypes.count ? pool.count : source,
            reference: reference,
            sameTarget: same,
            ownerTarget: owner,
            foreignTarget: foreign,
            nested: nested,
            alsoImplicit: alsoImplicit,
            mix: mix,
            places: places
        )
    }

    /// Whether `Outer` and `Outer.Inner` both name a drawn type, `Outer`
    /// through a `typealias` edge, and which type; whether `Alpha` and
    /// `Delta` have index rows naming each other; each local pair's
    /// draw (`localPairDraws`); whether `Delta` and `Echo` close an
    /// attribute's cycle; the shared pair (`sharedPair`); the edges of the
    /// types drawn for their names, the test edge, and the rows of a key's two
    /// spellings (`singleDraws`); what stands on the lines several records
    /// share (`crowding`); the added cycles (`cycleShape`); and the local type
    /// added where its owner is easily mistaken (`ownerShape`).
    static let pairsDraw = zip(
        Gen.bool(aliasPairRate),
        Gen<Int>.value(in: drawnTypes.indices),
        Gen.bool(cyclePairRate),
        localPairDraws,
        Gen.bool(attributeCycleRate),
        sharedPair,
        singleDraws,
        crowding,
        cycleShape,
        ownerShape
    )

    /// A drawn syntax pair or module edge.
    static let pairDraw = zip(
        Pick.element(of: pairSources),
        Pick.element(of: pairTargets),
        Gen<Int>.value(in: countRange),
        Pick.element(of: conditionalCounts)
    )
    .map { source, target, count, conditional in
        PairDraw(source: source, target: target, count: count, conditional: conditional)
    }

    /// The draws of `drawnTypes`: on the syntax side, how many USRs, and
    /// whether the type record is under an `#if`.
    static let typeDraws = zip(Gen.bool(syntaxRate), Pick.element(of: usrCounts), Gen.bool(ifConfigRate))
        .map { onSyntax, usrs, underIf in
            TypeDraw(onSyntax: onSyntax, usrs: usrs, underIf: underIf)
        }
        .array(of: drawnTypes.count...drawnTypes.count)

    /// The draw: facts for the product and the reference, and the
    /// product's facts with every list shuffled.
    static let drawn = zip(
        typeDraws,
        edgeDraw.array(of: edgeCount),
        rowDraw.array(of: rowCount),
        pairDraw.array(of: pairCount),
        pairDraw.array(of: pairCount),
        Gen.bool(systemRate).array(of: systemPairs.count...systemPairs.count),
        valueDeltas,
        Gen<Int>.value(in: 0...Int.max),
        Gen.bool(secondCollectorRate),
        pairsDraw
    )
    .map { types, edges, rows, pairs, moduleEdges, systems, deltas, seed, second, extra in
        Drawn(
            types: extra.9.types(
                extra.7.types(paired(types, second: second || extra.7.apart, shared: extra.5))
            ) + extra.8.types + extra.9.added + testTypeDraws,
            edges: (extra.0 ? Self.aliasPair(aliasSources, into: extra.1) : [])
                + (extra.4 ? [Self.attributeCycleEdge] : [])
                + extra.5.edges + extra.6.edges + extra.7.edges + extra.8.edges + extra.9.edges
                + Self.localEdges(extra.3) + edges,
            rows: (extra.2 ? Self.cycleRows : []) + (extra.4 ? Self.attributeCycleRows : [])
                + extra.5.rows + extra.6.rows + extra.7.rows + extra.8.rows + extra.9.rows
                + Self.localRows(extra.3) + rows,
            pairs: pairs,
            moduleEdges: moduleEdges,
            systems: systems,
            deltas: deltas,
            crowding: extra.7,
            added: extra.8,
            owners: extra.9,
            keys: keys(seed: seed)
        )
    }
}

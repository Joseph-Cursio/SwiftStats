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
//  it, and the free function's local that explains nothing). Imports
//  include `SwiftShims`, a module the toolchain implies. The module values are
//  the syntax pairs' counts, `ceAll` sometimes one more; type records sit
//  at each syntax type's line, sometimes under an `#if`, and an extension
//  record of `Beta` holds `Spark`'s; syntax cycles are
//  the syntax edges' SCCs and index cycles the `edge` rows' SCCs by key, as
//  the builders compute them. The engine has no `flatMap`, so everything,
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
    /// A `typeEdge` row's reference class: its type-mention, site and
    /// member bits.
    enum MaskClass: String, CaseIterable, Sendable {
        /// A type mention as an attribute's name and in an extension's
        /// head.
        case attributeExtensionHead
        /// A type mention only as an attribute's name, with `implicit` and
        /// `member`, as a property wrapper's.
        case attributeMember
        /// A type mention only as an attribute's name.
        case attributeName
        /// A type mention as an attribute's name and at a plain site.
        case attributePlain
        /// A type mention as an attribute's name and as a qualifier.
        case attributeQualifier
        /// A type mention as an attribute's name and in a signature.
        case attributeSignature
        /// No reference-class bit.
        case bare
        /// A type mention only in an extension's head.
        case extensionHead
        /// `implicit` and `member`.
        case implicitMember
        /// Only `implicit`.
        case implicitOnly
        /// Only `member`.
        case member
        /// Only `memberCase`.
        case memberCase
        /// A type mention at a signature site and a plain one.
        case mixedSites
        /// A type mention at a plain site.
        case plain
        /// A type mention only as a qualifier.
        case qualifier
        /// A qualifier mention with a member.
        case qualifierMember
        /// A type mention only in a signature.
        case signature

        /// The class's bits.
        var mask: TypeEdgeMask {
            switch self {
            case .attributeExtensionHead:
                [.typeMention, .siteExtensionHead, .siteAttributeName]
            case .attributeMember:
                [.implicit, .typeMention, .member, .siteAttributeName]
            case .attributeName:
                [.typeMention, .siteAttributeName]
            case .attributePlain:
                [.typeMention, .sitePlain, .siteAttributeName]
            case .attributeQualifier:
                [.typeMention, .siteQualifier, .siteAttributeName]
            case .attributeSignature:
                [.typeMention, .siteSignature, .siteAttributeName]
            case .implicitOnly:
                [.implicit]
            case .implicitMember:
                [.implicit, .member]
            case .member:
                [.member]
            case .memberCase:
                [.memberCase]
            case .mixedSites:
                [.typeMention, .siteSignature, .sitePlain]
            case .bare:
                []
            case .plain:
                [.typeMention, .sitePlain]
            case .qualifier:
                [.typeMention, .siteQualifier]
            case .qualifierMember:
                [.typeMention, .siteQualifier, .member]
            case .signature:
                [.typeMention, .siteSignature]
            case .extensionHead:
                [.typeMention, .siteExtensionHead]
            }
        }
    }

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
    /// value and an extension's static stored property's initial value.
    static let pool = [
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
    ]

    /// Two USRs, which makes a key shared.
    static let sharedUSRs = 2
    /// How many times one USR is listed among the counts.
    static let oneUSRWeight = 8
    /// How many USRs a type may have, weighted towards one.
    static let usrCounts = [0] + Array(repeating: 1, count: oneUSRWeight) + [sharedUSRs]
    /// How often a type is on the syntax side.
    static let syntaxRate: Float = 0.9
    /// How often the second `Collector` is drawn at all, on either side;
    /// with the first it shares a key.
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
    static let foreignTargetRate: Float = 0.2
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
    /// module the toolchain implies and a re-exported library.
    static let pairTargets = ["Core", "Ext", "Foundation", "Darwin", "Glibc", "Swift", "SwiftShims", "coupling_base"]
    /// The system modules a target may have an `indexSystemModule` row for.
    static let systemPairs = [
        ("Core", "Foundation"), ("Core", "Darwin"), ("Core", "Glibc"),
        ("Ext", "Foundation"), ("Ext", "Darwin"), ("Ext", "Glibc")
    ]
    /// How often a system module row is there.
    static let systemRate: Float = 0.4
    /// How many times no delta is listed among `ceAll`'s deltas.
    static let noDeltaWeight = 3
    /// What `ceAll` adds to the pairs' count, weighted towards nothing.
    static let ceDeltas = Array(repeating: 0, count: noDeltaWeight) + [1]
    /// The shuffle's keys, one per list position.
    static let shuffleKeys = 64

    /// A drawn syntax edge.
    static let edgeDraw = zip(
        Gen<Int>.value(in: pool.indices),
        Gen<Int>.value(in: pool.indices),
        Pick.element(of: edgeKinds),
        Gen.bool(aliasRate)
    )
    .map { source, target, kind, aliasOnly in
        EdgeDraw(source: source, target: target, kind: kind, aliasOnly: aliasOnly)
    }

    /// A drawn `typeEdge` row.
    static let rowDraw = zip(
        Gen<Int>.value(in: pool.indices),
        Gen<Int>.value(in: 0...pool.count),
        Pick.element(of: MaskClass.allCases),
        Gen.bool(sameTargetRate),
        Gen.bool(ownerTargetRate),
        Gen.bool(foreignTargetRate),
        Gen.bool(nestedRate),
        Gen.bool(alsoImplicitRate)
    )
    .map { target, source, reference, same, owner, foreign, nested, alsoImplicit in
        RowDraw(
            target: target,
            source: source,
            reference: reference,
            sameTarget: same,
            ownerTarget: owner,
            foreignTarget: foreign,
            nested: nested,
            alsoImplicit: alsoImplicit
        )
    }

    /// Whether `Outer` and `Outer.Inner` both name a drawn type, `Outer`
    /// through a `typealias` edge, and which type; whether `Alpha` and
    /// `Delta` have index rows naming each other; each local pair's
    /// draw (`localPairDraws`); and whether `Delta` and `Echo` close an
    /// attribute's cycle.
    static let pairsDraw = zip(
        Gen.bool(aliasPairRate),
        Gen<Int>.value(in: pool.indices),
        Gen.bool(cyclePairRate),
        localPairDraws,
        Gen.bool(attributeCycleRate)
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

    /// The types' draws: on the syntax side, how many USRs, and whether
    /// the type record is under an `#if`.
    static let typeDraws = zip(Gen.bool(syntaxRate), Pick.element(of: usrCounts), Gen.bool(ifConfigRate))
        .array(of: pool.count...pool.count)

    /// The draw: facts for the product and the reference, and the
    /// product's facts with every list shuffled.
    static let drawn = zip(
        typeDraws,
        edgeDraw.array(of: edgeCount),
        rowDraw.array(of: rowCount),
        pairDraw.array(of: pairCount),
        pairDraw.array(of: pairCount),
        Gen.bool(systemRate).array(of: systemPairs.count...systemPairs.count),
        Pick.element(of: ceDeltas).array(of: targets.count...targets.count),
        Gen<Int>.value(in: 0...Int.max),
        Gen.bool(secondCollectorRate),
        pairsDraw
    )
    .map { types, edges, rows, pairs, moduleEdges, systems, deltas, seed, second, extra in
        Drawn(
            types: types.enumerated().map { place, draw in
                let kept = place != secondCollector || second
                return TypeDraw(onSyntax: draw.0 && kept, usrs: kept ? draw.1 : 0, underIf: draw.2)
            },
            edges: (extra.0 ? Self.aliasPair(into: extra.1) : []) + (extra.4 ? [Self.attributeCycleEdge] : [])
                + Self.localEdges(extra.3) + edges,
            rows: (extra.2 ? Self.cycleRows : []) + (extra.4 ? Self.attributeCycleRows : [])
                + Self.localRows(extra.3) + rows,
            pairs: pairs,
            moduleEdges: moduleEdges,
            systems: systems,
            deltas: deltas,
            keys: keys(seed: seed)
        )
    }
}

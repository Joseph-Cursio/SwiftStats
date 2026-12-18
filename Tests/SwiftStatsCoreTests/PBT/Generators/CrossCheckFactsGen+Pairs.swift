//
//  CrossCheckFactsGen+Pairs.swift
//  SwiftStatsCoreTests
//
//  The edges and rows `CrossCheckFactsGen` sometimes adds before its drawn
//  ones (M7b, design §9.4): `Alpha` and `Delta` naming each other in the
//  index (a cross-module cycle); `Delta` naming `Echo` on both sides and
//  `Echo` naming `Delta` in the index only as an attribute (a cycle rule 16
//  explains, design erratum E10); the enclosing alias's two syntax edges
//  (rule 25, design erratum E8); and a local pair, a local type's syntax
//  edge and an index row from its owner to the same type (rule 13, design
//  erratum E5), the row's reference class and its owner-target and
//  third-target bits drawn, so that rule 11 sometimes comes first. The
//  local types' records reach each of rule 13's owner steps (step 11's
//  review and the audit): a record with a type path (`Collector`s, and
//  `Tucked` in the file-scoped `Outer.Hidden`, keyed by its type file), a
//  type record enclosing the local type's own (`Leaf` in a `Collector`'s
//  method, `Seed` in `Outer`'s stored property's initial value), the
//  `parentKey` chain alone (`Nest` in a nested function of `Echo.make()`,
//  its record in `Echo+Ext.swift`, where no type record holds it), the
//  type an extension names (`Spark` in the initial value of a static
//  stored property of an extension of `Beta`, none when `Beta` is off the
//  syntax side), and none (`Scratch`, in a free function).
//

import PropertyBased
@testable import SwiftStatsCore

extension CrossCheckFactsGen {
    /// One local pair's draw.
    struct LocalPairDraw: Sendable {
        /// Whether the pair is added.
        let added: Bool
        /// The type its edge and row name, an index into the pool.
        let target: Int
        /// Its row's reference class.
        let reference: MaskClass
        /// Whether its row is in its owner's target.
        let ownerTarget: Bool
        /// Whether its row is in a third target.
        let foreignTarget: Bool
    }

    /// `Nest`'s record, a function nested in `Ext.Echo.make()`.
    static let nestRecord = "Ext.Echo.make() / inner()"
    /// `Leaf`'s record, a method of the local `Collector` in
    /// `Core.Beta.make()`.
    static let leafRecord = "Core.Beta.make() / Collector.build()"
    /// `Tucked`'s record, a method of the file-scoped `Outer.Hidden`.
    static let tuckedRecord = "Core.Outer.Hidden.make() @ Outer.swift"
    /// `Seed`'s key context, `Outer`'s stored property's initial value,
    /// which no record has.
    static let seedContext = "Core::<context> Core::Outer::var value: Int = <initializer>"
    /// `Spark`'s key, the initial value of a static stored property of an
    /// extension of `Beta`, which no record has. It has no `<context>` token,
    /// as when the value's closure branches: SwiftCodeMetrics then scores the
    /// value, static or not, as a function of its own. Otherwise the key has
    /// the token (`seedContext`). No rule reads it.
    static let sparkContext = "Core::Beta::static let value: Int = <initializer>"

    /// Each local type's function record's enclosing type, and the records
    /// they are nested in.
    static let functionTypes = [
        "Core.Alpha.make()": CrossCheckFacts.FunctionType(module: "Core", typePath: "Alpha", typeFile: nil),
        "Core.Beta.make()": CrossCheckFacts.FunctionType(module: "Core", typePath: "Beta", typeFile: nil),
        "Core.helper()": CrossCheckFacts.FunctionType(module: "Core", typePath: nil, typeFile: nil),
        "Ext.Echo.make()": CrossCheckFacts.FunctionType(module: "Ext", typePath: "Echo", typeFile: nil),
        nestRecord: CrossCheckFacts.FunctionType(
            module: "Ext",
            typePath: nil,
            typeFile: nil,
            parentKey: "Ext.Echo.make()"
        ),
        leafRecord: CrossCheckFacts.FunctionType(
            module: "Core",
            typePath: nil,
            typeFile: nil,
            parentKey: "Core.Beta.make()"
        ),
        tuckedRecord: CrossCheckFacts.FunctionType(module: "Core", typePath: "Outer.Hidden", typeFile: "Outer.swift")
    ]

    /// Where `Nest`'s record is, in `Echo+Ext.swift`, where no type
    /// record holds it, so only the `parentKey` chain gives its owner.
    static let nestLines = 2...2
    /// Where `Leaf`'s record is, inside the `Collector`s' in
    /// `Collector.swift`.
    static let leafLines = 2...2
    /// Where `Seed`'s record is, inside `Outer`'s in `Outer.swift`.
    static let seedLines = 1...1
    /// Where `Spark`'s record is, inside the extension record of `Beta`.
    static let sparkLines = 2...2
    /// Where the extension record of `Beta` is, in `Beta+Ext.swift`.
    static let sparkExtensionLines = 1...3
    /// Where each local type's record sits when it isn't in its own file.
    static let localRecords = [
        "Nest": (file: "Echo+Ext.swift", lines: nestLines),
        "Leaf": (file: "Collector.swift", lines: leafLines),
        "Seed": (file: "Outer.swift", lines: seedLines),
        "Spark": (file: "Beta+Ext.swift", lines: sparkLines)
    ]
    /// The extension record of `Beta` holding `Spark`'s, there whenever
    /// `Spark` is on the syntax side.
    static let sparkExtension = CrossCheckFacts.TypeRecord(
        module: "Core",
        name: "Beta",
        file: "Beta+Ext.swift",
        isExtension: true,
        isLocal: false,
        range: SourceSpan(
            start: SourcePosition(line: sparkExtensionLines.lowerBound, column: 1),
            end: SourcePosition(line: sparkExtensionLines.upperBound, column: CrossCheckSamples.recordEndColumn)
        ),
        hasIfConfig: false
    )

    /// `Outer.Hidden`'s place in the pool.
    static let hiddenPlace = 4
    /// `Echo`'s place in the pool.
    static let echoPlace = 6
    /// `Nest`'s place in the pool.
    static let nestPlace = 13
    /// `Leaf`'s place in the pool.
    static let leafPlace = 14
    /// `Tucked`'s place in the pool.
    static let tuckedPlace = 15
    /// `Seed`'s place in the pool.
    static let seedPlace = 16
    /// `Spark`'s place in the pool.
    static let sparkPlace = 17
    /// `Scratch`'s local pair: its free function has no type, so the row
    /// comes from `Alpha`, which rule 13 must not credit.
    static let scratchPair = (local: scratchPlace, owner: cyclePair.core)
    /// The five owner-step local types' pairs, each with its owner's
    /// place: `Echo`, a `Collector`, `Outer.Hidden`, `Outer` and `Beta`.
    static let ownerPairs = [
        (local: nestPlace, owner: echoPlace), (local: leafPlace, owner: firstCollector),
        (local: tuckedPlace, owner: hiddenPlace), (local: seedPlace, owner: aliasSources.outer),
        (local: sparkPlace, owner: betaPlace)
    ]
    /// The local types' places in the pool, each with the place of the
    /// type whose index row the local pair adds: its owner, and `Alpha`
    /// for `Scratch`, which has none.
    static let localPairs = [
        (local: firstCollector, owner: cyclePair.core), (local: secondCollector, owner: betaPlace), scratchPair
    ] + ownerPairs
    /// How often each local type, on its own, has a syntax edge to a drawn
    /// type and its pair's owner an index row to the same type.
    static let localPairRate: Float = 0.3
    /// How often a local pair's row is in its owner's target.
    static let localOwnerTargetRate: Float = 0.5
    /// How often a local pair's row is in a third target.
    static let localForeignRate: Float = 0.5

    /// Each local pair's draw, in `localPairs`' order.
    static let localPairDraws = zip(
        Gen.bool(localPairRate),
        Gen<Int>.value(in: drawnTypes.indices),
        Pick.element(of: MaskClass.allCases),
        Gen.bool(localOwnerTargetRate),
        Gen.bool(localForeignRate)
    )
    .map { added, target, reference, owner, foreign in
        LocalPairDraw(added: added, target: target, reference: reference, ownerTarget: owner, foreignTarget: foreign)
    }
    .array(of: localPairs.count...localPairs.count)

    /// `Alpha` and `Delta` naming each other, each as a plain type mention
    /// from its own target.
    static let cycleRows = [(cyclePair.core, cyclePair.ext), (cyclePair.ext, cyclePair.core)].map { source, target in
        ownRow(from: source, to: target, reference: .plain, sameTarget: false)
    }

    /// `Delta` naming `Echo` as a stored property, the attribute cycle's
    /// edge on the syntax side.
    static let attributeCycleEdge = EdgeDraw(
        source: cyclePair.ext,
        target: echoPlace,
        kind: "stored_property",
        aliasOnly: false,
        detail: .plain
    )

    /// The attribute cycle's index rows: `Delta` naming `Echo` plainly,
    /// and `Echo` naming `Delta` only as an attribute.
    static let attributeCycleRows = [
        ownRow(from: cyclePair.ext, to: echoPlace, reference: .plain, sameTarget: true),
        ownRow(from: echoPlace, to: cyclePair.ext, reference: .attributeName, sameTarget: true)
    ]

    /// A row from the pool's type `source`, in its own target, to
    /// `target`, with `reference`'s bits and no other.
    static func ownRow(from source: Int, to target: Int, reference: MaskClass, sameTarget: Bool) -> RowDraw {
        RowDraw(
            target: target,
            source: source,
            reference: reference,
            sameTarget: sameTarget,
            ownerTarget: true,
            foreignTarget: false,
            nested: false,
            alsoImplicit: false,
            mix: .plain,
            places: .plain
        )
    }

    /// The syntax edges of the local pairs `draws` adds.
    static func localEdges(_ draws: [LocalPairDraw]) -> [EdgeDraw] {
        zip(localPairs, draws).compactMap { pair, draw in
            draw.added ? localEdge(pair, into: draw.target) : nil
        }
    }

    /// The index rows of the local pairs `draws` adds.
    static func localRows(_ draws: [LocalPairDraw]) -> [RowDraw] {
        zip(localPairs, draws).compactMap { pair, draw in
            draw.added ? localRow(pair, draw) : nil
        }
    }

    /// The local pair `pair`'s syntax edge: its local type naming the
    /// pool's type `target` as a stored property.
    static func localEdge(_ pair: (local: Int, owner: Int), into target: Int) -> EdgeDraw {
        EdgeDraw(source: pair.local, target: target, kind: "stored_property", aliasOnly: false, detail: .plain)
    }

    /// The local pair `pair`'s index row: its owner naming the drawn type
    /// with the drawn reference class, in the target's target, and in the
    /// owner's target and a third one as `draw` says.
    static func localRow(_ pair: (local: Int, owner: Int), _ draw: LocalPairDraw) -> RowDraw {
        RowDraw(
            target: draw.target,
            source: pair.owner,
            reference: draw.reference,
            sameTarget: true,
            ownerTarget: draw.ownerTarget,
            foreignTarget: draw.foreignTarget,
            nested: false,
            alsoImplicit: false,
            mix: .plain,
            places: .plain
        )
    }

    /// An enclosing alias's two edges into the pool's type `target`, from
    /// the places `sources`: the outer one's through a `typealias`, the
    /// inner one's as a stored property.
    static func aliasPair(_ sources: (outer: Int, inner: Int), into target: Int) -> [EdgeDraw] {
        [
            EdgeDraw(source: sources.outer, target: target, kind: "typealias", aliasOnly: false, detail: .plain),
            EdgeDraw(
                source: sources.inner,
                target: target,
                kind: "stored_property",
                aliasOnly: false,
                detail: .plain
            )
        ]
    }
}

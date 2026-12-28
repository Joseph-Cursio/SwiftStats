//
//  SyntaxAnalysisGen.swift
//  SwiftStatsCoreTests
//
//  Edits of one fixed package for a test of the edges' join (M7b, design
//  §2.4, §3.3, §3.6, §3.7 and erratum E15). The package is `+Base`'s two
//  files. A draw leaves out some of SwiftStats' type records and writes
//  SwiftCodeMetrics' edges, cycles and type references anew. Real source
//  gives few of these shapes: every type it declares has a record, no two
//  types share an identity, and no edge lacks a reference.
//
//  Beside plain edges, with their references, and strays, references that
//  mostly count for nothing, a draw may hold:
//  - `Book` as two types keyed by file, in either order, which map to one
//    identity;
//  - a cycle whose members' records are left out, both or one;
//  - a stored edge that no reference counts for;
//  - a declaration's reference that a range of each file holds, in an
//    `#if` of one;
//  - a declaration's reference whose one range isn't in the file its slot
//    was taken from.
//
//  Two shapes are synthetic: no SwiftCodeMetrics output has them. A second
//  entry for one source and target, and a reference with a target whose
//  bucket isn't `module`.
//
//  The engine has no `flatMap`, so every decision is drawn up front, as a
//  number where it picks from a list that depends on others, and
//  `Drafting` makes the draw of them. `BuilderJoinModel` says there which
//  types are stored, and its components are the cycles. `+Applying` edits
//  the package's analysis, and `+Labels` names what a draw holds.
//

import PropertyBased
import SwiftCodeMetrics
@testable import SwiftStatsCore

/// Draws edits of a fixed package's syntax analysis.
enum SyntaxAnalysisGen {
    /// How a reference is written.
    enum Spelling: Sendable {
        /// As a typealias.
        case alias
        /// By the type's last name.
        case plain
        /// With the module and the whole path.
        case qualified
        /// As a typealias, with the module.
        case qualifiedAlias
        /// As `Self`.
        case selfName

        /// The typealias's spelling that has the module when this one does.
        var aliased: Self {
            switch self {
            case .alias, .plain, .selfName:
                .alias
            case .qualified, .qualifiedAlias:
                .qualifiedAlias
            }
        }
    }

    /// Which records of a two-member cycle are left out.
    enum CycleShape: Sendable {
        /// Both members'.
        case empty
        /// The first member's.
        case lonely
        /// No such cycle is drawn.
        case plain
    }

    /// Where a reference stands and how it is written.
    struct ReferenceDraw: Sendable {
        /// Whether its type's declarations hold it, and not a function.
        let isDeclared: Bool
        /// Its slot, by its place among those it may stand at.
        let place: Int
        /// How it is written.
        let spelling: Spelling
    }

    /// What an edge says beside its ends.
    struct EdgeFacts: Sendable {
        /// Its kinds, one of them maybe twice.
        let kinds: [EdgeKind]
        /// Its target's class.
        let targetClass: TargetClass?
        /// Whether every mention is weak or unowned.
        let isWeak: Bool
    }

    /// An edge and its references.
    struct EdgeDraw: Sendable {
        /// Its source, by its place among the types.
        let source: Int
        /// Its target, by its place among the other types.
        let target: Int
        /// What it says.
        let facts: EdgeFacts
        /// Whether every reference is written as a typealias.
        let isAliased: Bool
        /// Its references.
        let references: [ReferenceDraw]
    }

    /// A reference drawn beside any edge.
    struct StrayDraw: Sendable {
        /// The type that holds it, by its place among the types.
        let holder: Int
        /// The type it names, by its place among the types.
        let target: Int
        /// Whether what it names resolved.
        let isResolved: Bool
        /// Where it is and how it is written.
        let reference: ReferenceDraw
    }

    /// Something a draw may hold, with the edge or the place it is about.
    struct Branch: Sendable {
        /// Below `chances`; it is drawn when this is one of the last few.
        let chance: Int
        /// Which of the places or edges it may be about.
        let pick: Int
        /// The edge it adds, when it adds one.
        let edge: EdgeDraw

        /// Whether it is drawn, being so `weight` times in `chances`.
        func isDrawn(_ weight: Int) -> Bool {
            chance >= chances - weight
        }
    }

    /// `Book` as two types.
    struct SplitDraw: Sendable {
        /// Whether it is two.
        let isDrawn: Bool
        /// Whether Two.swift's comes first.
        let isTurned: Bool
        /// Whether a type names both.
        let isNamed: Bool
        /// What the added edges say.
        let facts: EdgeFacts
        /// Where the second's record holds a reference.
        let place: Int
    }

    /// Every decision of a draw.
    struct Decisions: Sendable {
        /// The records left out, by their places in the package's list.
        let omitted: [Int]
        /// `Book` as two types.
        let split: SplitDraw
        /// The cycle, and which two types are its members.
        let cycle: (shape: CycleShape, pair: Int)
        /// The edges.
        let edges: [EdgeDraw]
        /// The strays.
        let strays: [StrayDraw]
        /// A stored edge to leave with no reference.
        let bare: Branch
        /// A reference that two files hold, in an `#if` of one.
        let halfConditional: Branch
        /// A reference that the other file alone holds.
        let elsewhere: Branch
        /// A second entry for a stored edge.
        let second: Branch
        /// A reference of another bucket for a stored edge.
        let offBucket: Branch
    }

    /// The largest number drawn to pick by: a multiple of every length up
    /// to ten, less one, so that no place is favoured in a short list.
    static let largestPick = 2_519
    /// How often some records are left out, one to three of them.
    static let omissionRate: Float = 0.4
    /// How many are then left out.
    static let omissionCount = 1...3
    /// How often `Book` is two types.
    static let splitRate: Float = 0.25
    /// How often a type then names both.
    static let namedRate: Float = 0.75
    /// How many times each of the cycle's shapes is listed: 20 in all.
    static let plainWeight = 13, lonelyWeight = 3, emptyWeight = 4
    /// The cycle's shapes, none first.
    static let cycleShapes = Array(repeating: CycleShape.plain, count: plainWeight)
        + Array(repeating: CycleShape.lonely, count: lonelyWeight)
        + Array(repeating: CycleShape.empty, count: emptyWeight)
    /// The paths of the two members a drawn cycle may have.
    static let cyclePairs = [["Cc", "Dd"], ["Bb.Inner", "Cc"], ["String", "Dd"]]
    /// How many plain edges are drawn.
    static let edgeCount = 2...9
    /// How many references each has.
    static let referenceCount = 1...3
    /// How often each of them is written as a typealias.
    static let aliasedRate: Float = 0.3
    /// How many strays are drawn.
    static let strayCount = 0...4
    /// How often a stray's name resolved.
    static let resolvedRate: Float = 0.8
    /// What a branch's weight is out of.
    static let chances = 20
    /// How often a stored edge is left with no reference.
    static let bareWeight = 5
    /// How often a reference is held by both files, in an `#if` of one.
    static let halfConditionalWeight = 4
    /// How often a reference's one range is in the other file.
    static let elsewhereWeight = 4
    /// How often a stored edge has a second entry.
    static let secondWeight = 4
    /// How often a stored edge has a reference of another bucket.
    static let offBucketWeight = 4
    /// The edge kinds SwiftCodeMetrics has.
    static let kinds: [EdgeKind] = [
        .body, .casePayload, .conformance, .constraint, .inheritance, .refinement, .signature, .storedProperty,
        .typealias, .wrapper
    ]
    /// How many kinds are drawn for an edge.
    static let kindCount = 1...3
    /// The target classes, none first.
    static let targetClasses: [TargetClass?] = [nil, .concrete, .namespace, .protocol, .view]
    /// The buckets a reference has that isn't to a type of the module.
    static let otherBuckets: [TypeBucket?] = [nil, .external, .platform]
    /// How a typealias is spelled.
    static let aliasText = "Alias"
    /// How it is spelled with the module.
    static let qualifiedAliasText = "\(module).\(aliasText)"
    /// The spellings, a typealias as often as the module's own two.
    static let spellings: [Spelling] = [.plain, .qualified, .alias, .qualifiedAlias, .selfName]

    /// A place in a list whose length depends on other decisions.
    static let pick = Gen<Int>.value(in: 0...largestPick)

    /// Where a reference is and how it is written.
    static let referenceDraw = zip(Gen.bool(), pick, Pick.element(of: spellings)).map { isDeclared, place, spelling in
        ReferenceDraw(isDeclared: isDeclared, place: place, spelling: spelling)
    }

    /// What an edge says.
    static let edgeFacts = zip(
        Pick.element(of: kinds).array(of: kindCount),
        Pick.element(of: targetClasses),
        Gen.bool()
    )
    .map { kinds, targetClass, isWeak in
        EdgeFacts(kinds: kinds, targetClass: targetClass, isWeak: isWeak)
    }

    /// An edge.
    static let edgeDraw = zip(pick, pick, edgeFacts, Gen.bool(aliasedRate), referenceDraw.array(of: referenceCount))
        .map { source, target, facts, isAliased, references in
            EdgeDraw(source: source, target: target, facts: facts, isAliased: isAliased, references: references)
        }

    /// A stray.
    static let strayDraw = zip(pick, pick, Gen.bool(resolvedRate), referenceDraw)
        .map { holder, target, isResolved, reference in
            StrayDraw(holder: holder, target: target, isResolved: isResolved, reference: reference)
        }

    /// `Book` as two types.
    static let splitDraw = zip(Gen.bool(splitRate), Gen.bool(), Gen.bool(namedRate), edgeFacts, pick)
        .map { isDrawn, isTurned, isNamed, facts, place in
            SplitDraw(isDrawn: isDrawn, isTurned: isTurned, isNamed: isNamed, facts: facts, place: place)
        }

    /// The records left out.
    static let omittedDraw = zip(
        Gen.bool(omissionRate),
        Gen<Int>.value(in: base.records.indices).array(of: omissionCount)
    )
    .map { isDrawn, places in
        isDrawn ? places : []
    }

    /// Something a draw may hold.
    static let branchDraw = zip(Gen<Int>.value(in: 0..<chances), pick, edgeDraw).map { chance, pick, edge in
        Branch(chance: chance, pick: pick, edge: edge)
    }

    /// The generator.
    static let drawn = zip(
        omittedDraw,
        splitDraw,
        zip(Pick.element(of: cycleShapes), pick),
        edgeDraw.array(of: edgeCount),
        strayDraw.array(of: strayCount),
        branchDraw,
        branchDraw,
        branchDraw,
        branchDraw,
        branchDraw
    )
    .map { omitted, split, cycle, edges, strays, bare, halfConditional, elsewhere, second, offBucket in
        var drafting = Drafting(Decisions(
            omitted: omitted,
            split: split,
            cycle: (shape: cycle.0, pair: cycle.1),
            edges: edges,
            strays: strays,
            bare: bare,
            halfConditional: halfConditional,
            elsewhere: elsewhere,
            second: second,
            offBucket: offBucket
        ))
        return drafting.drafted()
    }
}

//
//  SyntaxAnalysisGen.Drafting+Branches.swift
//  SwiftStatsCoreTests
//
//  The things a draw of `SyntaxAnalysisGen` may hold beside plain edges and
//  strays, each put there by a decision of its own: the cycle whose
//  members' records are left out, `Book` as two types, a declaration's
//  reference where the two files' ranges meet, an edge with no reference,
//  and the two synthetic shapes.
//

import SwiftCodeMetrics
@testable import SwiftStatsCore

extension SyntaxAnalysisGen.Drafting {
    /// Adds the edges of the cycle whose members' records are left out.
    mutating func addCycle() {
        guard decisions.cycle.shape != .plain else {
            return
        }
        let pair = SyntaxAnalysisGen.cyclePairs[decisions.cycle.pair % SyntaxAnalysisGen.cyclePairs.count]
        let members = pair.compactMap { path in types.first { $0.path == path } }
        for (source, target) in zip(members, members.reversed()) {
            add(decisions.split.facts, from: source, to: target)
        }
        marks.cycle = members
    }

    /// With `Book` split, gives each half an edge and the second's
    /// record a function's reference to the first's target; and when
    /// drawn, lets `Cc` name both halves.
    mutating func addSplit() {
        let halves = types.filter { $0.path == SyntaxAnalysisGen.splitPath }
        guard decisions.split.isDrawn, let first = halves.first, let second = halves.last else {
            return
        }
        let facts = decisions.split.facts
        let (aaType, bbType, ccType) = (named("Aa"), named("Bb"), named("Cc"))
        add(facts, from: first, to: aaType)
        add(facts, from: second, to: bbType)
        let own = slots(of: second)
        let inSecond = BuilderJoinModel.Reference(
            holder: nil,
            slot: own[decisions.split.place % own.count],
            target: aaType,
            bucket: .module,
            spelling: text(.plain, of: aaType)
        )
        references.append(inSecond)
        marks.inSecond = inSecond
        guard decisions.split.isNamed, marks.cycle.contains(ccType) == false else {
            return
        }
        halves.forEach { add(facts, from: ccType, to: $0) }
        let named = slots(of: ccType)
        let toSecond = BuilderJoinModel.Reference(
            holder: ccType,
            slot: named[decisions.split.place % named.count],
            target: second,
            bucket: .module,
            spelling: text(.plain, of: second)
        )
        references.append(toSecond)
        marks.toSecond = toSecond
    }

    /// The declaration's reference of `branch` at one of `posts`, added
    /// with its edge when the branch is drawn.
    mutating func posted(
        _ branch: SyntaxAnalysisGen.Branch,
        isDrawn: Bool,
        at posts: [SyntaxAnalysisGen.Post]
    ) -> BuilderJoinModel.Reference? {
        let open = posts.filter { post in
            types.contains { $0.path == post.path && $0.file == nil && marks.cycle.contains($0) == false }
        }
        guard isDrawn, open.isEmpty == false else {
            return nil
        }
        let post = open[branch.pick % open.count]
        let holder = named(post.path)
        let target = target(of: branch.edge, from: holder)
        add(branch.edge.facts, from: holder, to: target)
        let spelling = branch.edge.references.first?.spelling ?? .plain
        let reference = BuilderJoinModel.Reference(
            holder: holder,
            slot: post.slot,
            target: target,
            bucket: .module,
            spelling: text(spelling, of: target)
        )
        references.append(reference)
        return reference
    }

    /// Takes the references that count for one stored edge away.
    mutating func bareEdge() {
        let places = storedEdges
        guard decisions.bare.isDrawn(SyntaxAnalysisGen.bareWeight), places.isEmpty == false else {
            return
        }
        let edge = edges[places[decisions.bare.pick % places.count]]
        let reading = SyntaxAnalysisGen.Reading(draw)
        references.removeAll { reference in
            reading.standing(of: reference).map { $0.source == edge.source && $0.target == edge.target } ?? false
        }
        marks.bare = edge
    }

    /// Adds a reference of another bucket beside one stored edge's.
    mutating func addOffBucket() {
        let places = storedEdges
        let branch = decisions.offBucket
        guard branch.isDrawn(SyntaxAnalysisGen.offBucketWeight), places.isEmpty == false else {
            return
        }
        let edge = edges[places[branch.pick % places.count]]
        let own = slots(of: edge.source)
        let reference = BuilderJoinModel.Reference(
            holder: edge.source,
            slot: own[branch.edge.source % own.count],
            target: edge.target,
            bucket: SyntaxAnalysisGen.otherBuckets[branch.edge.target % SyntaxAnalysisGen.otherBuckets.count],
            spelling: text(.alias, of: edge.target)
        )
        references.append(reference)
        marks.offBucket = reference
    }

    /// Adds a second entry for one stored edge, somewhere after it, with
    /// another set of kinds.
    mutating func addSecondEntry() {
        let places = storedEdges
        let branch = decisions.second
        guard branch.isDrawn(SyntaxAnalysisGen.secondWeight), places.isEmpty == false else {
            return
        }
        let place = places[branch.pick % places.count]
        let edge = edges[place]
        let facts = branch.edge.facts
        let isAlike = Set(facts.kinds) == Set(edge.kinds)
        let entry = BuilderJoinModel.DrawnEdge(
            source: edge.source,
            target: edge.target,
            kinds: isAlike ? SyntaxAnalysisGen.kinds.filter { edge.kinds.contains($0) == false } : facts.kinds,
            targetClass: facts.targetClass,
            isWeakOrUnowned: facts.isWeak
        )
        let after = edges.count - place
        edges.insert(entry, at: place + 1 + branch.edge.source % after)
        marks.second = entry
    }
}

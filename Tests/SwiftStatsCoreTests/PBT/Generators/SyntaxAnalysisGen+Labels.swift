//
//  SyntaxAnalysisGen+Labels.swift
//  SwiftStatsCoreTests
//
//  What a draw of `SyntaxAnalysisGen` holds, read from the draw alone and
//  never from the product. A shape with a decision of its own is counted
//  from that decision's mark, and only when the rest of the draw leaves it
//  its effect: the reference in the second `Book`'s record, say, only when
//  both halves have a record and the first's edge is stored.
//

import SwiftCodeMetrics
@testable import SwiftStatsCore

extension SyntaxAnalysisGen {
    /// Where a reference counts, by the package's notes.
    struct Standing {
        /// The type it counts for.
        let source: BuilderJoinModel.ModuleType
        /// The type it names.
        let target: BuilderJoinModel.ModuleType
        /// The files that may hold it.
        let files: [String]
        /// Whether it is in an `#if` of each of them, if any.
        let isConditional: Bool
    }

    /// Reads where a draw's references count.
    struct Reading {
        /// The package after the draw's edits.
        let model: BuilderJoinModel
        /// The records that aren't left out, by their places.
        let present: [Int]
        /// The stored types.
        let stored: [BuilderJoinModel.ModuleType]

        /// The references each stored edge is given.
        var credited: [Standing] {
            model.draw.references.compactMap(standing)
        }

        /// A reading of `draw`.
        init(_ draw: BuilderJoinModel.Draw) {
            model = BuilderJoinModel(base: base, draw: draw)
            present = base.records.indices.filter { draw.omitted.contains($0) == false }
            stored = model.storedTypes
        }

        /// Whether the edge from `source` to `target` is stored.
        func isStored(
            _ source: BuilderJoinModel.ModuleType,
            _ target: BuilderJoinModel.ModuleType
        ) -> Bool {
            stored.contains(source) && stored.contains(target)
                && model.draw.edges.contains { $0.source == source && $0.target == target }
        }

        /// Where `reference` counts; nil when it does for no stored edge.
        func standing(of reference: BuilderJoinModel.Reference) -> Standing? {
            let slot = base.slots[reference.slot]
            let innermost = slot.enclosing.first(where: present.contains).map { base.records[$0] }
            guard reference.bucket == .module, let target = reference.target,
                  let source = reference.holder ?? innermost.flatMap(owner), isStored(source, target) else {
                return nil
            }
            let ranges = model.joinedRecords(of: source) + model.extensions(of: source)
            let held = ranges.filter { $0.range.contains(slot.offset) }.map(\.file)
            let files = reference.holder == nil ? [slot.file] : held
            return Standing(
                source: source,
                target: target,
                files: files,
                isConditional: files.isEmpty == false && files.allSatisfy { isConditional(slot.offset, in: $0) }
            )
        }

        /// Whether `offset` is in an `#if` of `file`.
        func isConditional(_ offset: Int, in file: String) -> Bool {
            base.files.contains { $0.name == file && $0.conditionals.contains { $0.contains(offset) } }
        }

        /// The type `record` declares or extends.
        private func owner(of record: BuilderJoinModel.Record) -> BuilderJoinModel.ModuleType? {
            model.moduleTypes.first { $0.path == record.type && ($0.file ?? record.file) == record.file }
        }
    }

    /// When both halves of `Book` have a record, so one identity.
    static let sharedIdentity = "two types on one identity"
    /// When the second's record holds a reference the first has an edge for.
    static let referenceInSecond = "a reference in the second type's record"
    /// When a type with an edge to the first names the second.
    static let referenceToSecond = "a reference to the second type"
    /// When both members of a drawn cycle have no record.
    static let emptyCycle = "a cycle with no stored member"
    /// When one has.
    static let lonelyCycle = "a cycle with one stored member"
    /// When a decision left a stored edge with no reference.
    static let bareEdge = "a stored edge left with no reference"
    /// When a stored edge has a second entry.
    static let secondEntry = "a second entry for one edge"
    /// When a stored edge has a reference of another bucket.
    static let offBucket = "a reference of another bucket"
    /// When a declaration's reference is held by both files, in an `#if` of
    /// one.
    static let halfConditional = "a declaration's reference held by two files, in an #if of one"
    /// When its one range isn't in its slot's file.
    static let elsewhere = "a declaration's reference held by the other file alone"
    /// When a credited reference has no place.
    static let placeless = "a credited reference with no place"
    /// When one edge has a reference by a typealias and one by a name.
    static let mixedSpelling = "a typealias and a name on one edge"
    /// When every reference of an edge is by a typealias.
    static let aliasOnly = "an edge by typealias alone"
    /// When one of them has the module before it.
    static let qualifiedAliasOnly = "an edge by typealias alone, one with its module"
    /// When some of an edge's references are in an `#if`.
    static let mixedConditional = "some of an edge's references in an #if"
    /// When an edge has an end that isn't stored.
    static let droppedEdge = "an edge that isn't stored"
    /// When an extension's record is left out.
    static let omittedExtension = "an extension's record left out"

    /// The texts that spell a typealias.
    static let aliasTexts = [aliasText, qualifiedAliasText]

    /// The labels a property over these draws must reach.
    static let required = [
        sharedIdentity, referenceInSecond, referenceToSecond, emptyCycle, lonelyCycle, bareEdge, secondEntry,
        offBucket, halfConditional, elsewhere, placeless, mixedSpelling, aliasOnly, qualifiedAliasOnly,
        mixedConditional, droppedEdge, omittedExtension
    ]

    /// The labels of `drawn`.
    static func labels(of drawn: SyntaxAnalysisCase) -> [String] {
        let reading = Reading(drawn.draw)
        return markLabels(of: drawn.marks, reading: reading) + edgeLabels(of: drawn.draw, reading: reading)
    }

    /// The labels of what single decisions put in a draw.
    private static func markLabels(of marks: SyntaxAnalysisCase.Marks, reading: Reading) -> [String] {
        let halves = reading.model.joinedTypes.filter { $0.file != nil }
        let isShared = halves.count > 1
        let first = isShared ? halves.first : nil
        let storedMembers = marks.cycle.count { reading.stored.contains($0) }
        let isInSecond = first.map { half in
            marks.inSecond?.target.map { reading.isStored(half, $0) } ?? false
        }
        let isToSecond = first.map { half in
            marks.toSecond?.holder.map { reading.isStored($0, half) } ?? false
        }
        let halfHeld = marks.halfConditional.flatMap(reading.standing)
        let isHalfHeld = halfHeld.map { $0.files.count > 1 } ?? false
        let isElsewhere = marks.elsewhere.map { reference in
            let files = reading.standing(of: reference)?.files ?? []
            return files.count == 1 && files.contains(base.slots[reference.slot].file) == false
        }
        return [
            (isShared, sharedIdentity),
            (isInSecond ?? false, referenceInSecond),
            (isToSecond ?? false, referenceToSecond),
            (marks.cycle.isEmpty == false && storedMembers == 0, emptyCycle),
            (storedMembers == 1, lonelyCycle),
            (marks.bare != nil, bareEdge),
            (marks.second != nil, secondEntry),
            (marks.offBucket != nil, offBucket),
            (isHalfHeld, halfConditional),
            (isElsewhere ?? false, elsewhere)
        ].filter(\.0).map(\.1)
    }

    /// The labels of the edges and their references, whatever put them
    /// there.
    private static func edgeLabels(of draw: BuilderJoinModel.Draw, reading: Reading) -> [String] {
        let credited = zip(draw.references, draw.references.map(reading.standing)).compactMap { reference, standing in
            standing.map { (isAlias: aliasTexts.contains(reference.spelling), text: reference.spelling, standing: $0) }
        }
        let groups = Dictionary(grouping: credited) { [$0.standing.source, $0.standing.target] }.values
        let byAlias = groups.filter { $0.allSatisfy(\.isAlias) }
        return [
            (credited.contains { $0.standing.files.count != 1 }, placeless),
            (groups.contains { Set($0.map(\.isAlias)).count > 1 }, mixedSpelling),
            (byAlias.isEmpty == false, aliasOnly),
            (byAlias.contains { $0.contains { $0.text == qualifiedAliasText } }, qualifiedAliasOnly),
            (groups.contains { Set($0.map(\.standing.isConditional)).count > 1 }, mixedConditional),
            (draw.edges.contains { reading.isStored($0.source, $0.target) == false }, droppedEdge),
            (draw.omitted.contains { base.records[$0].isExtension }, omittedExtension)
        ].filter(\.0).map(\.1)
    }
}

//
//  SyntaxAnalysisGen+Drafting.swift
//  SwiftStatsCoreTests
//
//  Makes a draw of `SyntaxAnalysisGen`'s decisions, one kind of thing
//  after another. A later step may ask which edges are stored, which
//  `BuilderJoinModel` answers from the records left out; no step reads the
//  product. SwiftCodeMetrics lists an edge once for a source and target,
//  so a pair drawn again is passed over, but for the second entry, which
//  comes last. The members of a drawn cycle have no other edge out, so the
//  cycle stays theirs alone.
//

import SwiftCodeMetrics
@testable import SwiftStatsCore

extension SyntaxAnalysisGen {
    /// Makes a draw of its decisions.
    struct Drafting {
        /// The decisions.
        let decisions: Decisions
        /// The records left out.
        let omitted: Set<Int>
        /// The files `Book` is keyed by, in order.
        let splitFiles: [String]
        /// The module's types.
        let types: [BuilderJoinModel.ModuleType]
        /// The types some record joins and no other's identity shadows.
        let stored: [BuilderJoinModel.ModuleType]
        /// The edges so far.
        var edges: [BuilderJoinModel.DrawnEdge] = []
        /// The references so far.
        var references: [BuilderJoinModel.Reference] = []
        /// What single decisions put in the draw.
        var marks = SyntaxAnalysisCase.Marks()

        /// The draw so far.
        var draw: BuilderJoinModel.Draw {
            BuilderJoinModel.Draw(omitted: omitted, splitFiles: splitFiles, edges: edges, references: references)
        }

        /// The stored edges so far, by their places.
        var storedEdges: [Int] {
            edges.indices.filter { stored.contains(edges[$0].source) && stored.contains(edges[$0].target) }
        }

        /// The draw's start: its records and types.
        init(_ decisions: Decisions) {
            self.decisions = decisions
            let pair = cyclePairs[decisions.cycle.pair % cyclePairs.count]
            let gone = switch decisions.cycle.shape {
            case .empty:
                pair
            case .lonely:
                Array(pair.prefix(1))
            case .plain:
                [String]()
            }
            omitted = Set(decisions.omitted + base.records.indices.filter { gone.contains(base.records[$0].type) })
            let files = [path(oneName), path(twoName)]
            splitFiles = decisions.split.isDrawn ? (decisions.split.isTurned ? files.reversed() : files) : []
            let model = BuilderJoinModel(
                base: base,
                draw: BuilderJoinModel.Draw(omitted: omitted, splitFiles: splitFiles, edges: [], references: [])
            )
            types = model.moduleTypes
            stored = model.storedTypes
        }

        /// The draw.
        mutating func drafted() -> SyntaxAnalysisCase {
            addCycle()
            decisions.edges.forEach { addEdge($0) }
            addSplit()
            marks.halfConditional = posted(
                decisions.halfConditional,
                isDrawn: decisions.halfConditional.isDrawn(halfConditionalWeight),
                at: halfConditionalPosts
            )
            marks.elsewhere = posted(
                decisions.elsewhere,
                isDrawn: decisions.elsewhere.isDrawn(elsewhereWeight),
                at: elsewherePosts
            )
            decisions.strays.forEach { addStray($0) }
            bareEdge()
            addOffBucket()
            addSecondEntry()
            return SyntaxAnalysisCase(draw: draw, marks: marks)
        }

        /// Adds the edge `draw` with its references, unless its pair has
        /// one.
        mutating func addEdge(_ draw: EdgeDraw) {
            let source = types[draw.source % types.count]
            let target = target(of: draw, from: source)
            guard add(draw.facts, from: source, to: target) else {
                return
            }
            for reference in draw.references {
                let own = slots(of: source)
                references.append(BuilderJoinModel.Reference(
                    holder: reference.isDeclared ? source : nil,
                    slot: own[reference.place % own.count],
                    target: target,
                    bucket: .module,
                    spelling: text(draw.isAliased ? reference.spelling.aliased : reference.spelling, of: target)
                ))
            }
        }

        /// Adds a reference that no edge was drawn for.
        mutating func addStray(_ draw: StrayDraw) {
            let target = types[draw.target % types.count]
            references.append(BuilderJoinModel.Reference(
                holder: draw.reference.isDeclared ? types[draw.holder % types.count] : nil,
                slot: draw.reference.place % base.slots.count,
                target: draw.isResolved ? target : nil,
                bucket: .module,
                spelling: text(draw.reference.spelling, of: target)
            ))
        }

        /// Adds an edge that says `facts`, unless its pair has one or its
        /// source is in the drawn cycle; whether it did.
        @discardableResult
        mutating func add(
            _ facts: EdgeFacts,
            from source: BuilderJoinModel.ModuleType,
            to target: BuilderJoinModel.ModuleType
        ) -> Bool {
            let isTaken = edges.contains { $0.source == source && $0.target == target }
            guard isTaken == false, marks.cycle.contains(source) == false else {
                return false
            }
            edges.append(BuilderJoinModel.DrawnEdge(
                source: source,
                target: target,
                kinds: facts.kinds,
                targetClass: facts.targetClass,
                isWeakOrUnowned: facts.isWeak
            ))
            return true
        }

        /// The module's type at `path`, the first half of a split one.
        func named(_ path: String) -> BuilderJoinModel.ModuleType {
            types.first { $0.path == path } ?? BuilderJoinModel.ModuleType(path: path, file: nil)
        }

        /// The target of the edge `draw`: a type other than `source`.
        func target(
            of draw: EdgeDraw,
            from source: BuilderJoinModel.ModuleType
        ) -> BuilderJoinModel.ModuleType {
            let others = types.filter { $0 != source }
            return others[draw.target % others.count]
        }

        /// The slots whose innermost record is one of `type`'s, by their
        /// places.
        func slots(of type: BuilderJoinModel.ModuleType) -> [Int] {
            base.slots.indices.filter { place in
                base.slots[place].enclosing.first.map { index in
                    let record = base.records[index]
                    return record.type == type.path && (type.file ?? record.file) == record.file
                } ?? false
            }
        }

        /// `target` written as `spelling` says.
        func text(_ spelling: Spelling, of target: BuilderJoinModel.ModuleType) -> String {
            switch spelling {
            case .alias:
                aliasText
            case .plain:
                target.path.split(separator: ".").last.map(String.init) ?? target.path
            case .qualified:
                "\(module).\(target.path)"
            case .qualifiedAlias:
                qualifiedAliasText
            case .selfName:
                "Self"
            }
        }
    }
}

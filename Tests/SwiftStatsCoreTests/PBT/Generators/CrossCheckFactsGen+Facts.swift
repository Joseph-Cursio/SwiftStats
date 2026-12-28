//
//  CrossCheckFactsGen+Facts.swift
//  SwiftStatsCoreTests
//
//  One draw of `CrossCheckFactsGen` built into facts (M7b, design §9.4):
//  the product's `CrossCheckFacts`, the same facts as the reference's
//  `CrossCheckReference.Facts`, and the product's facts with every list,
//  and each cycle's members, in another order. A drawn edge or row the
//  types don't allow is left out: an endpoint not on its side, a self
//  edge, a group as a target, a production type naming a test type, a
//  `typeEdge` row whose referenced type or owner has no USR. Pairs and
//  module edges keep the first of each (from, to); a module edge into
//  itself is left out.
//

import PropertyBased
@testable import SwiftStatsCore
import Testing

extension CrossCheckFactsGen {
    /// One type's draw.
    struct TypeDraw: Sendable {
        /// Whether it is on the syntax side.
        let onSyntax: Bool
        /// How many USRs it has; a test type and a group have none.
        let usrs: Int
        /// Whether its type record is under an `#if`.
        let underIf: Bool
    }

    /// One draw, built.
    struct Drawn: Sendable, CustomTestStringConvertible {
        /// Where a top-level type's record is, in its own file.
        static let typeRecord = 1...3
        /// Where `Outer.Inner`'s record is, inside `Outer`'s in `Outer.swift`.
        static let innerRecord = 2...2
        /// Where `Outer.Hidden`'s record is, inside `Outer`'s in `Outer.swift`.
        static let hiddenRecord = 3...3
        /// Where each nested type's record is.
        static let nestedRecords = ["Outer.Inner": innerRecord, "Outer.Hidden": hiddenRecord]

        /// The product's facts.
        let facts: CrossCheckFacts
        /// The same facts, as the reference reads them.
        let reference: CrossCheckReference.Facts
        /// The product's facts with every list in another order.
        let shuffled: CrossCheckFacts
        /// The reference classes of the rows kept.
        let rowClasses: Set<MaskClass>
        /// What stands on the crowded lines.
        let crowding: Crowding
        /// The cycles added whole.
        let added: CycleShape
        /// The local type added where its owner is easily mistaken.
        let owners: OwnerShape
        /// What is added to the module values.
        let deltas: ValueDeltas

        /// The facts' types, edges, rows, pairs and module edges, one per
        /// line, in ASCII (`PBTTrace.ascii`).
        var testDescription: String {
            let types = facts.syntaxTypes.map { "syntax \(Self.name($0.identity))" }
                + facts.indexTypes.map { "index \($0.module).\($0.typePath) \($0.usr) cycle \($0.cycle ?? 0)" }
            let edges = facts.syntaxEdges.map { edge in
                "edge \(Self.name(edge.source)) -> \(Self.name(edge.target)) \(edge.kinds) alias \(edge.aliasOnly) "
                    + "\(edge.targetClass ?? "?") x\(edge.references) "
                    + "under if \(edge.conditionalReferences.map(String.init) ?? "?") \(Place(edge))"
            }
            let rows = facts.typeEdges.map { row in
                "row \(row.source.map { "\($0.module).\($0.typePath)" } ?? row.container ?? "?") -> "
                    + "\(row.target.module).\(row.target.typePath) \(row.mask.names) \(Place(row))"
            }
            let pairs = facts.syntaxPairs.map { pair in
                "pair \(pair.fromModule) -> \(pair.toModule) \(pair.conditionalFacts)/\(pair.facts)"
            }
                + facts.moduleEdges.map { "module \($0.fromModule) -> \($0.toModule) files \($0.files)" }
                + facts.systemModules.map { "system \($0.module) \($0.systemModule)" }
                + facts.typeRecords.filter(\.hasIfConfig).map { "under #if \($0.file)" }
            let shapes = [crowding.description, added.description, owners.description, deltas.description]
            return PBTTrace.ascii((types + edges + rows + pairs + shapes).joined(separator: "\n"))
        }

        /// The draw built from its parts.
        init(
            types: [TypeDraw],
            edges: [EdgeDraw],
            rows: [RowDraw],
            pairs: [PairDraw],
            moduleEdges: [PairDraw],
            systems: [Bool],
            deltas: ValueDeltas,
            crowding: Crowding,
            added: CycleShape,
            owners: OwnerShape,
            keys: [Int]
        ) {
            self.crowding = crowding
            self.added = added
            self.owners = owners
            self.deltas = deltas
            var built = CrossCheckFacts()
            built.indexRun = CrossCheckSamples.ranIndex
            built.targets = CrossCheckFactsGen.targets
            built.functionTypes = CrossCheckFactsGen.functionTypes
            let held = Self.addTypes(types, to: &built)
            CrossCheckFactsGen.place(crowding, in: &built)
            CrossCheckFactsGen.place(owners, in: &built)
            Self.addEdges(edges, to: &built)
            rowClasses = Self.addRows(rows, usrs: held, to: &built)
            Self.addCycles(to: &built)
            CrossCheckFactsGen.place(added, in: &built)
            Self.addModules(pairs: pairs, moduleEdges: moduleEdges, systems: systems, to: &built)
            CrossCheckFactsGen.addValues(deltas, to: &built)
            facts = built
            reference = CrossCheckFactsGen.reference(built)
            shuffled = CrossCheckFactsGen.shuffled(built, keys: keys)
        }

        /// `identity` on one line.
        static func name(_ identity: SyntaxTypeIdentity) -> String {
            let local = identity.localTo.isEmpty ? "" : " in \(identity.localTo)"
            return "\(identity.module).\(identity.typePath)\(identity.kindClass == .group ? " (group)" : "")\(local)"
        }

        /// Adds the pool's types `draws` puts on each side, with their type
        /// records; returns each pool type's USRs. The syntax side takes the
        /// first of two types of one identity.
        private static func addTypes(_ draws: [TypeDraw], to facts: inout CrossCheckFacts) -> [[String]] {
            var usrs: [[String]] = []
            var present: Set<SyntaxTypeIdentity> = []
            for (place, identity) in CrossCheckFactsGen.pool.enumerated() {
                let draw = draws[place]
                let unindexed = identity.module == "CoreTests" || identity.kindClass == .group
                let held = (0..<(unindexed ? 0 : draw.usrs)).map { "s:\(place).\($0)" }
                usrs.append(held)
                for usr in held {
                    facts.indexTypes.append(CrossCheckSamples.indexType(identity, usr: usr, cycle: nil))
                }
                guard draw.onSyntax, present.insert(identity).inserted else {
                    continue
                }
                let (file, lines) = CrossCheckFactsGen.record(ofPlace: place)
                facts.syntaxTypes.append(CrossCheckFacts.SyntaxType(
                    identity: identity,
                    isTest: identity.module == "CoreTests",
                    file: file,
                    line: lines.lowerBound
                ))
                if identity.kindClass == .nominal {
                    facts.typeRecords.append(CrossCheckSamples.record(
                        of: identity,
                        file: file,
                        lines: lines,
                        ifConfig: draw.underIf
                    ))
                }
                if place == CrossCheckFactsGen.sparkPlace {
                    facts.typeRecords.append(CrossCheckFactsGen.sparkExtension)
                }
            }
            return usrs
        }

        /// Adds the syntax edges among `draws` the syntax types allow, the
        /// first of each pair of endpoints.
        private static func addEdges(_ draws: [EdgeDraw], to facts: inout CrossCheckFacts) {
            let present = Set(facts.syntaxTypes.map(\.identity))
            var seen: Set<[SyntaxTypeIdentity]> = []
            for draw in draws {
                let source = CrossCheckFactsGen.pool[draw.source]
                let target = CrossCheckFactsGen.pool[draw.target]
                let namesTest = source.module != "CoreTests" && target.module == "CoreTests"
                guard present.contains(source), present.contains(target), source != target,
                      target.kindClass == .nominal, namesTest == false, seen.insert([source, target]).inserted else {
                    continue
                }
                facts.syntaxEdges.append(CrossCheckFacts.SyntaxEdge(
                    source: source,
                    target: target,
                    kinds: [draw.kind],
                    targetClass: CrossCheckFactsGen.targetClass(ofPlace: draw.target),
                    aliasOnly: draw.aliasOnly,
                    references: draw.detail.references,
                    conditionalReferences: CrossCheckFactsGen.conditionalReferences(of: draw),
                    file: draw.detail.place.file,
                    line: draw.detail.place.line
                ))
            }
        }

        /// Adds the `typeEdge` rows among `draws` whose referenced type and
        /// owner have USRs, each with its reference class's bits and
        /// `implicit` when drawn, once at each of its places, the first of
        /// them, when its owner is the earlier type in the pool, or the last
        /// with its second class's bits too, and once for each spelling of its
        /// container, when it has no owner; returns the classes of the rows
        /// with no second one.
        private static func addRows(
            _ draws: [RowDraw],
            usrs: [[String]],
            to facts: inout CrossCheckFacts
        ) -> Set<MaskClass> {
            var classes: Set<MaskClass> = []
            for draw in draws where usrs[draw.target].isEmpty == false {
                let target = CrossCheckFactsGen.pool[draw.target]
                let owner = draw.source < CrossCheckFactsGen.pool.count ? CrossCheckFactsGen.pool[draw.source] : nil
                if owner != nil, usrs[draw.source].isEmpty {
                    continue
                }
                let own = draw.mix.own ?? draw.reference
                var mask = own.mask.union(draw.alsoImplicit ? .implicit : [])
                mask.formUnion(draw.mix.bothTargets ? [.sameTarget, .otherTarget] : [])
                mask.insert(draw.sameTarget ? .sameTarget : .otherTarget)
                if draw.ownerTarget {
                    mask.insert(.ownerTarget)
                }
                if draw.foreignTarget {
                    mask.insert(.foreignTarget)
                }
                if draw.nested {
                    mask.insert(.nested)
                }
                if let owner, CrossCheckKey(owner) != CrossCheckKey(target) {
                    mask.insert(.edge)
                }
                let places = draw.places.all
                let mixed = mask.union(draw.mix.extra?.mask ?? [])
                let mixedPlace = draw.source < draw.target ? 0 : places.count - 1
                let number = draw.target % CrossCheckFactsGen.outsideNames.count
                let containers = owner == nil ? CrossCheckFactsGen.containerSpellings(number: number) : [nil]
                facts.typeEdges += places.enumerated().flatMap { index, place in
                    containers.map { container in
                        CrossCheckFacts.TypeEdge(
                            target: CrossCheckKey(target),
                            source: owner.map(CrossCheckKey.init),
                            container: container,
                            mask: CrossCheckFactsGen.placed(index == mixedPlace ? mixed : mask, of: draw),
                            file: place.file,
                            line: place.line,
                            column: place.column
                        )
                    }
                }
                if draw.mix.extra == nil {
                    classes.insert(own)
                }
            }
            return classes
        }

        /// Sets the syntax cycles, the syntax edges' SCCs, and each USR's
        /// index cycle, the `edge` rows' SCCs by key, numbered in the order of
        /// the USRs' first rows.
        private static func addCycles(to facts: inout CrossCheckFacts) {
            facts.syntaxCycles = CrossCheckFactsGen.components(
                nodes: facts.syntaxTypes.map(\.identity),
                edges: facts.syntaxEdges.map { ($0.source, $0.target) }
            )
            let rows = facts.typeEdges.filter { $0.mask.contains(.edge) }
            var seen: Set<CrossCheckKey> = []
            let keys = facts.indexTypes.map(CrossCheckKey.init).filter { seen.insert($0).inserted }
            let cycles = CrossCheckFactsGen.components(
                nodes: keys,
                edges: rows.compactMap { row in row.source.map { ($0, row.target) } }
            )
            var numbers: [CrossCheckKey: Int] = [:]
            for (number, members) in cycles.enumerated() {
                for key in members {
                    numbers[key] = number + 1
                }
            }
            facts.indexTypes = facts.indexTypes.map { row in
                CrossCheckSamples.indexType(
                    SyntaxTypeIdentity(
                        module: row.module,
                        typePath: row.typePath,
                        typeFile: row.typeFile ?? "",
                        kindClass: .nominal,
                        localTo: ""
                    ),
                    usr: row.usr,
                    cycle: numbers[CrossCheckKey(row)]
                )
            }
        }

        /// Adds the syntax pairs, module edges and system modules drawn.
        /// A `package` edge goes to a target of the facts, or to one with no
        /// Swift source, which the facts don't list (`unscannedTarget`).
        private static func addModules(
            pairs: [PairDraw],
            moduleEdges: [PairDraw],
            systems: [Bool],
            to facts: inout CrossCheckFacts
        ) {
            let names = Set(CrossCheckFactsGen.targets.map(\.name) + [CrossCheckFactsGen.unscannedTarget])
            var seen: Set<[String]> = []
            for draw in pairs where seen.insert([draw.source, draw.target]).inserted {
                let count = max(draw.count, 1)
                facts.syntaxPairs.append(CrossCheckSamples.pair(
                    draw.source,
                    draw.target,
                    facts: count,
                    conditional: min(draw.conditional, count)
                ))
            }
            seen = []
            let distinct = moduleEdges.filter { draw in
                draw.source != draw.target && seen.insert([draw.source, draw.target]).inserted
            }
            for draw in distinct {
                let files = draw.count
                facts.moduleEdges.append(IndexModuleEdge(
                    fromModule: draw.source,
                    toModule: draw.target,
                    kind: names.contains(draw.target) ? .package : .dependency,
                    references: files > 0 ? files : nil,
                    files: files
                ))
            }
            facts.systemModules = zip(CrossCheckFactsGen.systemPairs, systems).compactMap { pair, present in
                present ? IndexSystemModule(module: pair.0, systemModule: pair.1) : nil
            }
        }
    }

    /// Where the record of the pool's type `place` is: in the file named
    /// after its path, when no list says otherwise.
    static func record(ofPlace place: Int) -> (file: String, lines: ClosedRange<Int>) {
        let path = pool[place].typePath
        let nested = Drawn.nestedRecords[path].map { (file: "Outer.swift", lines: $0) }
        return nested ?? localRecords[path] ?? namedRecords[place] ?? crowdedRecords[place] ?? cycleRecords[place]
            ?? ownerRecords[place] ?? (file: path + ".swift", lines: Drawn.typeRecord)
    }
}

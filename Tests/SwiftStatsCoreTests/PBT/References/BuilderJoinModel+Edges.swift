//
//  BuilderJoinModel+Edges.swift
//  SwiftStatsCoreTests
//
//  The model's edges, the references credited to them and its cycles.
//  Written from the M7b design, §2.4 and erratum E15, the readings settled
//  for them and the type signatures; its author had not read the files
//  under `Sources/SwiftStatsCore/Coupling` or their tests.
//

import SwiftCodeMetrics
@testable import SwiftStatsCore

extension BuilderJoinModel {
    /// Where a credited reference stands.
    struct Position {
        /// Its file.
        let file: String
        /// Its byte offset in the file's tree.
        let offset: Int
        /// Its line.
        let line: Int
    }

    /// A reference that counts for an edge.
    struct Credit {
        /// The type it counts for.
        let source: ModuleType
        /// The type it names.
        let target: ModuleType
        /// Its position, when it has one.
        let position: Position?
        /// Whether it counts as in an `#if`.
        let isConditional: Bool
        /// Whether it spells through a typealias.
        let isAlias: Bool
    }

    /// The report's edges: the first entry for each pair of stored types.
    var edges: [StoredEdge] {
        let stored = storedTypes
        let credits = draw.references.compactMap(credit)
        var seen: [[ModuleType]] = []
        var found: [StoredEdge] = []
        for edge in draw.edges where stored.contains(edge.source) && stored.contains(edge.target) {
            let ends = [edge.source, edge.target]
            if seen.contains(ends) == false {
                seen.append(ends)
                found.append(storedEdge(edge, credits: credits.filter { [$0.source, $0.target] == ends }))
            }
        }
        return found.sorted { Self.precedes(Self.key($0), Self.key($1)) }
    }

    /// How many of the edges SwiftCodeMetrics lists have an end that isn't
    /// stored.
    var droppedEdges: Int {
        let stored = storedTypes
        return draw.edges.count { stored.contains($0.source) == false || stored.contains($0.target) == false }
    }

    /// The cycles SwiftCodeMetrics reports: the components of two or more
    /// over all the drawn edges, those that aren't stored included.
    var reportedCycles: [Set<ModuleType>] {
        ReachabilityModel.components(nodes: moduleTypes, edges: draw.edges.map { ($0.source, $0.target) })
    }

    /// The report's cycles: each with its stored members, if they are two
    /// or more, numbered largest first and then by first member.
    var cycles: [StoredCycle] {
        let stored = storedTypes
        var kept: [[SyntaxTypeIdentity]] = []
        for cycle in reportedCycles {
            let members = stored.filter { cycle.contains($0) }.map { identity(of: $0) }
            if members.count > 1 {
                kept.append(members.sorted { Self.precedes(Self.key($0), Self.key($1)) })
            }
        }
        kept.sort { lhs, rhs in
            lhs.count == rhs.count
                ? Self.precedes(lhs.flatMap { Self.key($0) }, rhs.flatMap { Self.key($0) })
                : lhs.count > rhs.count
        }
        return kept.enumerated().map { StoredCycle(number: $0.offset + 1, members: $0.element) }
    }

    /// The texts an edge is ordered by.
    private static func key(_ edge: StoredEdge) -> [String] {
        key(edge.source) + key(edge.target)
    }

    /// Whether `spelling` names `target` through a typealias: its last
    /// component is neither the target's own name nor `Self`.
    private static func isAlias(_ spelling: String, of target: ModuleType) -> Bool {
        let last = spelling.split(separator: ".").last
        return last != target.path.split(separator: ".").last && last != "Self"
    }

    /// The stored form of `edge` with the references credited to it.
    private func storedEdge(_ edge: DrawnEdge, credits: [Credit]) -> StoredEdge {
        let first = credits.compactMap(\.position).min { lhs, rhs in
            lhs.file == rhs.file ? lhs.offset < rhs.offset : Self.precedes([lhs.file], [rhs.file])
        }
        return StoredEdge(
            source: identity(of: edge.source),
            target: identity(of: edge.target),
            kinds: Set(edge.kinds.map(\.rawValue)).sorted { Self.precedes([$0], [$1]) },
            targetClass: edge.targetClass?.rawValue,
            weakOrUnowned: edge.isWeakOrUnowned,
            references: credits.count,
            aliasOnly: credits.isEmpty == false && credits.allSatisfy(\.isAlias),
            conditionalReferences: credits.count(where: \.isConditional),
            file: first?.file,
            line: first?.line
        )
    }

    /// What `reference` counts for: nothing unless it names a type of the
    /// module and stands in, or is held by, a type.
    private func credit(_ reference: Reference) -> Credit? {
        guard reference.bucket == .module, let target = reference.target else {
            return nil
        }
        let slot = base.slots[reference.slot]
        let isAlias = Self.isAlias(reference.spelling, of: target)
        guard let holder = reference.holder else {
            return placedType(of: slot).map { source in
                Credit(
                    source: source,
                    target: target,
                    position: Position(file: slot.file, offset: slot.offset, line: slot.line),
                    isConditional: slot.isConditional,
                    isAlias: isAlias
                )
            }
        }
        let files = candidateFiles(of: holder, holding: slot.offset)
        return Credit(
            source: holder,
            target: target,
            position: files.count == 1 ? files.first.map { position(slot.offset, in: $0) } : nil,
            isConditional: files.isEmpty == false && files.allSatisfy { file in
                file.conditionals.contains { $0.contains(slot.offset) }
            },
            isAlias: isAlias
        )
    }

    /// The type a function's reference at `slot` stands in: the innermost
    /// record's that SwiftStats has, an extension's being the type it
    /// extends. Nil in a free function.
    private func placedType(of slot: Slot) -> ModuleType? {
        guard let index = slot.enclosing.first(where: { draw.omitted.contains($0) == false }) else {
            return nil
        }
        let record = base.records[index]
        return moduleTypes.first { $0.path == record.type && ($0.file ?? record.file) == record.file }
    }

    /// The file of each candidate range of `holder` that holds `offset`:
    /// the ranges of the records that join it and of all its extensions. An
    /// extension's record and its fact are one range.
    private func candidateFiles(of holder: ModuleType, holding offset: Int) -> [SourceFile] {
        (joinedRecords(of: holder) + extensions(of: holder))
            .filter { $0.range.contains(offset) }
            .compactMap { record in base.files.first { $0.name == record.file } }
    }

    /// The position of `offset` in `file`, its line read from the file's.
    private func position(_ offset: Int, in file: SourceFile) -> Position {
        Position(file: file.name, offset: offset, line: file.lineStarts.count { $0 <= offset })
    }
}

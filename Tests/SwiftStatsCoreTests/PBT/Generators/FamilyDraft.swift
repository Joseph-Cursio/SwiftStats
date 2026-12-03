//
//  FamilyDraft.swift
//  SwiftStatsCoreTests
//
//  The rows of one snapshot as the families property draws them (PRD
//  §6.6, `FunctionFamily`): roots with nested records two deep, computed
//  properties' accessors (no parent key), each in a file of its own
//  drawing, maybe with a function nested in the getter, and orphans,
//  nested records whose parent row is left out, maybe with their own
//  nested records. Every key is distinct, as `KeyCollisions` makes them;
//  the rows come in a drawn order, and each starts on its position in it
//  (so lines are distinct, and their order isn't the keys'). The
//  expected families come from the draft, not from the rows' parent
//  keys: one per root and per orphan (decided 2026-12-01: a record whose
//  parent row is missing is its own family's root), and one per computed
//  property and file, with no root and the property's key as its id;
//  members sorted by key and line, families by id, file and first line.
//

@testable import SwiftStatsCore
import Testing

/// A snapshot's rows drafted by family.
struct FamilyDraft: Sendable, CustomTestStringConvertible {
    /// A family as the property compares it.
    struct Summary: Hashable, Sendable {
        /// Its id.
        let id: String
        /// Its root's key, or nil.
        let root: String?
        /// Its members' keys, in order.
        let members: [String]
        /// Its file.
        let file: String
    }

    /// A record of the draft, before it is a row.
    struct Entry: Sendable {
        /// Its key.
        let key: String
        /// Its kind.
        let kind: FunctionKind
        /// Its accessor kind, for an accessor.
        let accessorKind: String?
        /// Its file.
        let file: String
        /// Its parent's key, or nil.
        let parentKey: String?
        /// The key of the family it belongs to in the draft: the root's,
        /// the orphan's, or the property's with its file.
        let family: String
    }

    /// The records, in the draft's order.
    let entries: [Entry]
    /// The keys of the families with a root, roots and orphans, in the
    /// draft's order.
    let rootKeys: [String]
    /// The keys of the orphans.
    let orphanKeys: [String]
    /// The order the rows come in: each entry's index in `entries`.
    let order: [Int]

    /// The rows, in the drawn order, each starting on its position.
    var rows: [FunctionRow] {
        order.indices.map { position in
            let entry = entries[order[position]]
            let start = SourcePosition(line: position + 1, column: 1)
            let record = FunctionRecord(
                key: entry.key,
                module: "Lib",
                kind: entry.kind,
                name: "f",
                accessorKind: entry.accessorKind,
                file: entry.file,
                range: SourceSpan(start: start, end: start),
                strippedLines: 1,
                bodyLines: 1,
                parameterCount: 0,
                isDocumented: false,
                isAsync: false,
                bodyHash: "0a0a0a0a0a0a0a0a",
                parentKey: entry.parentKey,
                ifConfig: nil,
                role: .production,
                access: .internal
            )
            return FunctionRow(record, snapshotId: 0)
        }
    }

    /// The families the draft makes, in order.
    var expected: [Summary] {
        let lines = Dictionary(uniqueKeysWithValues: order.indices.map { (entries[order[$0]].key, $0 + 1) })
        let grouped = Dictionary(grouping: entries, by: \.family)
        let families = grouped.map { family, members -> (summary: Summary, line: Int) in
            let sorted = members.sorted { ($0.key, lines[$0.key] ?? 0) < ($1.key, lines[$1.key] ?? 0) }
            let root = sorted.first { $0.key == family }
            let id = root?.key ?? Self.ownerKey(of: sorted[0])
            let head = root ?? sorted[0]
            return (Summary(id: id, root: root?.key, members: sorted.map(\.key), file: head.file), lines[head.key] ?? 0)
        }
        return families.sorted { ($0.summary.id, $0.summary.file, $0.line) < ($1.summary.id, $1.summary.file, $1.line) }
            .map(\.summary)
    }

    /// The draft's rows by key and parent, in ASCII.
    var testDescription: String {
        let listed = order.map { index in
            let entry = entries[index]
            return "\(entry.key) [\(entry.file)\(entry.parentKey.map { " under \($0)" } ?? "")]"
        }
        return PBTTrace.ascii("rows \(listed.joined(separator: "; "))")
    }

    /// An accessor's key without its ` { kind }` part: its property's.
    static func ownerKey(of entry: Entry) -> String {
        guard let kind = entry.accessorKind, entry.key.hasSuffix(" { \(kind) }") else {
            return entry.key
        }
        return String(entry.key.dropLast(" { \(kind) }".count))
    }
}

//
//  FunctionFamily.swift
//  SwiftStatsCore
//
//  A function record with its nested functions and accessors, or a computed
//  property's accessors (PRD §6.6): the unit `diff` reports changes on. A
//  record whose parent key names no row is its own family's root, with its
//  nested records (decided 2026-12-01), as one with no parent is. Keys
//  and files are ordered in NFC by their bytes (`NFC.precedes`, decided
//  2026-12-08).
//

/// A family of function records.
struct FunctionFamily: Hashable, Sendable {
    /// The root's key, or the property's key without its accessor part.
    let id: String
    /// The record with no parent row (no parent key, or one naming no
    /// row); nil for a computed property's accessors.
    let root: FunctionRow?
    /// Every record in the family, sorted by key in NFC by its bytes,
    /// then line.
    let members: [FunctionRow]

    /// The family's file.
    var file: String {
        root?.file ?? members[0].file
    }

    /// The family's kind.
    var kind: FunctionKind {
        root?.kind ?? .accessor
    }

    /// The family's module.
    var module: String {
        members[0].module
    }

    /// The root's body hash, or the accessors' hashes together.
    var bodyHash: String {
        root?.bodyHash ?? accessors.map { "\($0.accessorKind ?? ""):\($0.bodyHash)" }.joined(separator: ",")
    }

    /// The root's body lines, or its accessors' together.
    var bodyLines: Int {
        root?.bodyLines ?? accessors.reduce(0) { $0 + $1.bodyLines }
    }

    /// The root's stripped lines, or its accessors' together.
    var strippedLines: Int {
        root?.strippedLines ?? accessors.reduce(0) { $0 + $1.strippedLines }
    }

    /// A computed property's accessors; empty for a family with a root.
    var accessors: [FunctionRow] {
        root == nil ? members.filter(Self.isPropertyAccessor) : []
    }

    /// What tells this family from any other in its snapshot: its key,
    /// file and first line.
    var identity: String {
        "\(id)\u{0}\(file)\u{0}\(startLine)"
    }

    /// Where the family starts, for ordering.
    var startLine: Int {
        root?.startLine ?? members[0].startLine
    }

    /// The families `rows` form, sorted by id, then file, each in NFC by
    /// its bytes, then first line.
    static func families(_ rows: [FunctionRow]) -> [Self] {
        let byKey = Dictionary(grouping: rows.indices) { rows[$0].key }
        var groups: [String: [Int]] = [:]
        for index in rows.indices {
            groups[group(of: index, in: rows, byKey: byKey), default: []].append(index)
        }
        return groups.values.map { indices in
            let familyMembers = indices.map { rows[$0] }.sorted(by: memberOrder)
            let familyRoot = familyMembers.first { isRoot($0, byKey: byKey) }
            return Self(id: familyRoot?.key ?? ownerKey(of: familyMembers[0]), root: familyRoot, members: familyMembers)
        }
        .sorted(by: familyOrder)
    }

    /// Whether record `lhs` comes before `rhs` in a family: by key in NFC
    /// by its bytes, then line. `!=` on a `String` reads NFC too, so the
    /// guard ties exactly where the order does.
    private static func memberOrder(_ lhs: FunctionRow, _ rhs: FunctionRow) -> Bool {
        lhs.key != rhs.key ? NFC.precedes(lhs.key, rhs.key) : lhs.startLine < rhs.startLine
    }

    /// Whether family `lhs` comes before `rhs`: by id, then file, each in
    /// NFC by its bytes, then first line.
    private static func familyOrder(_ lhs: Self, _ rhs: Self) -> Bool {
        if lhs.id != rhs.id {
            return NFC.precedes(lhs.id, rhs.id)
        }
        if lhs.file != rhs.file {
            return NFC.precedes(lhs.file, rhs.file)
        }
        return lhs.startLine < rhs.startLine
    }

    /// Whether `row` is a computed property's accessor, which has no parent record.
    static func isPropertyAccessor(_ row: FunctionRow) -> Bool {
        row.kind == .accessor && row.parentKey == nil
    }

    /// Whether `row` heads its family: it is no computed property's
    /// accessor, and it has no parent key or one naming no row of the
    /// snapshot. Such an orphan is its own root (decided 2026-12-01), so
    /// its kind and body hash are its own.
    private static func isRoot(_ row: FunctionRow, byKey: [String: [Int]]) -> Bool {
        guard isPropertyAccessor(row) == false else {
            return false
        }
        return row.parentKey.map { byKey[$0] == nil } ?? true
    }

    /// A property accessor's key without its ` { get }` part.
    static func ownerKey(of row: FunctionRow) -> String {
        guard let accessor = row.accessorKind,
              let range = row.key.range(of: " { \(accessor) }", options: .backwards) else {
            return row.key
        }
        return row.key.replacingCharacters(in: range, with: "")
    }

    /// The family `rows[index]` belongs to: its root's index, or a computed
    /// property's key and file. A missing parent makes a record its own root.
    /// A nested record is in its parent's file, so of several rows with the
    /// parent's key, as history's files can hold, that file's is its parent.
    private static func group(of index: Int, in rows: [FunctionRow], byKey: [String: [Int]]) -> String {
        var current = index
        var seen: Set<Int> = [index]
        while let parent = rows[current].parentKey,
              let candidates = byKey[parent],
              let parentIndex = candidates.first(where: { rows[$0].file == rows[current].file }) ?? candidates.first,
              seen.insert(parentIndex).inserted {
            current = parentIndex
        }
        let top = rows[current]
        if isPropertyAccessor(top) {
            return "property\u{0}\(ownerKey(of: top))\u{0}\(top.file)"
        }
        return "record\u{0}\(current)"
    }

    /// This family with each key `keys` holds, its members' and their
    /// parents', replaced by the one it gives.
    func replacingKeys(_ keys: [String: String]) -> Self {
        guard members.contains(where: { keys[$0.key] != nil }) else {
            return self
        }
        let renamed = members.map { row in
            var copy = row
            copy.key = keys[row.key] ?? row.key
            copy.parentKey = row.parentKey.map { keys[$0] ?? $0 }
            return copy
        }
        let newRoot = root.flatMap { root in zip(members, renamed).first { $0.0.key == root.key }?.1 }
        return Self(id: newRoot?.key ?? Self.ownerKey(of: renamed[0]), root: newRoot, members: renamed)
    }
}

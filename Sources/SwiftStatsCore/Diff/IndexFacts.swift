//
//  IndexFacts.swift
//  SwiftStatsCore
//
//  What `diff` reads from the two snapshots' index results (M7, design
//  §3.6, §10.3): each side's primary USR by record key, only when the
//  `index` collector compares, so the `usr` match rule and the `usr
//  changed` facts never rest on results that don't compare. A key held by
//  several records keeps its first record's USR, as the store's rows do;
//  those records' families share the key, so the `usr` rule finds the USR
//  on several roots and matches none of them.
//

import Foundation

/// Each side's primary USRs, for the `usr` match rule and the `usr
/// changed` facts.
struct IndexFacts {
    /// What tells a file's private names apart in a USR: 32 digits of a
    /// hash of the file's name.
    private static var fileHash: Regex<Substring> {
        /33_[0-9A-F]{32}LL/
    }
    /// What the USR of an observer that a macro moved ends with: a class,
    /// struct or enum and a name in it that starts with `_`. That of a
    /// property written so does too. The name has the file's hash after it
    /// only when its type isn't private. A local variable's name isn't in a
    /// type, and has a number like `L0_`, not a name's length, before a `_`.
    private static var underscored: Regex<Substring> {
        /[CVO][0-9]+_(?![0-9A-F]{32}LL).*v[wW]$/
    }

    /// What parts a record's key from its parent's.
    private static let keySeparator = " / "

    /// No USRs: the index doesn't compare, or isn't read.
    static let empty = Self(old: [:], new: [:])

    /// The older snapshot's primary USRs, by record key.
    let old: [String: String]
    /// The newer snapshot's primary USRs, by record key.
    let new: [String: String]

    /// Facts holding `old` and `new`, each side's primary USRs by record
    /// key, as they are.
    init(old: [String: String], new: [String: String]) {
        self.old = old
        self.new = new
    }

    /// The primary USRs of `old` and `new`'s index results; none on either
    /// side unless the `index` collector is among `compared`.
    init(old: StoredIndex?, new: StoredIndex?, compared: Set<String>) {
        guard compared.contains(IndexAdapter.name), let old, let new else {
            self = .empty
            return
        }
        self.init(old: Self.primaries(of: old.report), new: Self.primaries(of: new.report))
    }

    /// `report`'s primary USRs by record key, the first record's for a key
    /// held by several.
    private static func primaries(of report: IndexReport) -> [String: String] {
        var usrs: [String: String] = [:]
        var seen: Set<String> = []
        for record in report.records where seen.insert(record.key).inserted {
            usrs[record.key] = record.usr
        }
        return usrs
    }

    /// Whether `before` and `after`, the USRs of an observer, differ only as
    /// a macro makes them: just one is that of its private twin, or both
    /// are, in a file whose name changed.
    private static func isSameObserver(_ before: String, _ after: String) -> Bool {
        before.contains(underscored) != after.contains(underscored) || isSameButFile(before, after)
    }

    /// Whether `before` and `after` differ in their files' hashes at most.
    private static func isSameButFile(_ before: String, _ after: String) -> Bool {
        SpelledName(before.replacing(fileHash, with: "")) == SpelledName(after.replacing(fileHash, with: ""))
    }

    /// The keys of the observers the record keyed `key` is written in.
    private static func observers(around key: String) -> [String] {
        let above = key.ranges(of: keySeparator).map { String(key[..<$0.lowerBound]) }
        return above.filter { around in
            let own = around.components(separatedBy: keySeparator).last ?? around
            return ["{ willSet }", "{ didSet }"].contains { own.contains($0) }
        }
    }

    /// Whether `before` and `after`, the USRs of `record`, differ only as a
    /// macro makes them: it is an observer whose do, or is written in one a
    /// macro moved on just one side, or on both in a file whose name
    /// changed. Only the observer's USR tells whether it moved: one of a
    /// function in it can have a private type's name.
    private func isSameButMoved(_ record: FunctionRow, _ before: String, _ after: String) -> Bool {
        if ["willSet", "didSet"].contains(record.accessorKind), Self.isSameObserver(before, after) {
            return true
        }
        return Self.observers(around: record.key).contains { observer in
            guard let older = old[observer], let newer = new[observer] else {
                return false
            }
            let isMoved = older.contains(Self.underscored)
            return isMoved != newer.contains(Self.underscored) || isMoved && Self.isSameButFile(before, after)
        }
    }

    /// The records of `pairs` (older, newer) whose key is the same on both
    /// sides and whose primary USR, held on both, differs: the key now
    /// names another declaration (a retargeted typealias, a type moved to
    /// another module). A `willSet` or `didSet` that a macro such as
    /// `@Observable` moves has the USR of a private twin of its property,
    /// and a function written in it one that starts with that: each is left
    /// out when only the macro or the file's name made it change.
    /// Sorted by key, then the older USR, each in NFC by
    /// its bytes (`NFC.precedes`); never a delta.
    func changes(_ pairs: [(FunctionRow, FunctionRow)]) -> [USRChange] {
        pairs.compactMap { older, newer -> USRChange? in
            guard older.key == newer.key, let before = old[older.key], let after = new[newer.key],
                  SpelledName(before) != SpelledName(after),
                  isSameButMoved(newer, before, after) == false else {
                return nil
            }
            return USRChange(key: newer.key, before: before, after: after)
        }
        .sorted { lhs, rhs in
            lhs.key != rhs.key ? NFC.precedes(lhs.key, rhs.key) : NFC.precedes(lhs.before, rhs.before)
        }
    }
}

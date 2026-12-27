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

/// Each side's primary USRs, for the `usr` match rule and the `usr
/// changed` facts.
struct IndexFacts {
    /// What tells a file's private names apart in a USR: 32 digits of a
    /// hash of the file's name.
    private static var fileHash: Regex<Substring> {
        /33_[0-9A-F]{32}LL/
    }
    /// What the USR of an observer that a macro moved holds: the name of a
    /// private property that starts with `_`. One written so holds it too.
    private static var underscored: Regex<Substring> {
        /[0-9]_(?![0-9A-F]{32}LL).*33_[0-9A-F]{32}LL/
    }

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

    /// Whether `before` and `after`, the USRs of the observer `record`,
    /// differ only as a macro makes them: just one is that of its private
    /// twin, or both are, in a file whose name changed.
    private static func isSameObserver(_ record: FunctionRow, _ before: String, _ after: String) -> Bool {
        guard ["willSet", "didSet"].contains(record.accessorKind) else {
            return false
        }
        return before.contains(underscored) != after.contains(underscored)
            || SpelledName(before.replacing(fileHash, with: "")) == SpelledName(after.replacing(fileHash, with: ""))
    }

    /// The records of `pairs` (older, newer) whose key is the same on both
    /// sides and whose primary USR, held on both, differs: the key now
    /// names another declaration (a retargeted typealias, a type moved to
    /// another module). A `willSet` or `didSet` that a macro such as
    /// `@Observable` moves has the USR of a private twin of its property:
    /// it is left out when only the macro or the file's name made it change.
    /// Sorted by key, then the older USR, each in NFC by
    /// its bytes (`NFC.precedes`); never a delta.
    func changes(_ pairs: [(FunctionRow, FunctionRow)]) -> [USRChange] {
        pairs.compactMap { older, newer -> USRChange? in
            guard older.key == newer.key, let before = old[older.key], let after = new[newer.key],
                  SpelledName(before) != SpelledName(after),
                  Self.isSameObserver(newer, before, after) == false else {
                return nil
            }
            return USRChange(key: newer.key, before: before, after: after)
        }
        .sorted { lhs, rhs in
            lhs.key != rhs.key ? NFC.precedes(lhs.key, rhs.key) : NFC.precedes(lhs.before, rhs.before)
        }
    }
}

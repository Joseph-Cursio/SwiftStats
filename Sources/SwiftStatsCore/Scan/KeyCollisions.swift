//
//  KeyCollisions.swift
//  SwiftStatsCore
//
//  Keys are meant to be unique, but code the compiler would reject, or
//  declarations the key doesn't yet tell apart, can collide. Rather than drop
//  a record, colliding keys get the file appended (then the line, then the
//  column), descendants follow their parent's new key, and each collision is
//  reported as a warning.
//

/// Makes record keys unique.
enum KeyCollisions {
    /// Rounds of renaming before giving up: a rename can only collide again
    /// through a descendant whose prefix changed, so a few rounds suffice.
    private static let maximumRounds = 4
    /// The start of a collision's warning, before the key that collided.
    static let warningLead = "key shared by several declarations, disambiguated by location: "

    /// `records` with unique keys, plus one warning per original key that
    /// collided.
    static func resolve(_ records: [FunctionRecord]) -> (records: [FunctionRecord], warnings: [ScanWarning]) {
        var state = RenamingState(records: records)
        var collided = Set<String>()
        for _ in 0..<maximumRounds {
            let groups = Dictionary(grouping: records.indices) { state.keys[$0] }.filter { $0.value.count > 1 }
            if groups.isEmpty {
                break
            }
            // A parent's key is a prefix of its children's, so sorted order
            // renames parents first; a child whose prefix has already changed
            // is no longer in its group. Keys sort by NFC bytes, the scan's
            // rule for texts. A parent's key comes before its children's,
            // which go on with ` / `, under either order.
            for (key, group) in groups.sorted(by: { NFC.precedes($0.key, $1.key) }) {
                let members = group.filter { state.keys[$0] == key }
                guard members.count > 1 else {
                    continue
                }
                collided.insert(key)
                for index in members {
                    state.rename(index, to: key + suffix(for: index, among: members, in: records, key: key))
                }
            }
        }
        let resolved = records.indices.map { index in
            records[index].replacingKeys(key: state.keys[index], parentKey: state.parentKeys[index])
        }
        let warnings = collided.sorted(by: NFC.precedes).map { key in
            ScanWarning(file: nil, message: warningLead + key)
        }
        return (resolved, warnings)
    }

    /// The key each record of `records`, whose keys a scan made unique as
    /// `resolved` (in the same order), would have were its file scanned
    /// alone, by its key in `resolved`; only where the two differ, which
    /// takes a key that several files share. History reads one file at a
    /// time (PRD §7.13), so these are the keys it knows such records by.
    static func keysInFile(of records: [FunctionRecord], resolved: [FunctionRecord]) -> [String: String] {
        let files = Set(records.indices.filter { records[$0].key != resolved[$0].key }.map { records[$0].file })
        let members = records.indices.filter { files.contains(records[$0].file) }
        let byFile = Dictionary(grouping: members) { records[$0].file }
        var keys: [String: String] = [:]
        for indices in byFile.values {
            let alone = resolve(indices.map { records[$0] }).records
            for (index, record) in zip(indices, alone) where record.key != resolved[index].key {
                keys[resolved[index].key] = record.key
            }
        }
        return keys
    }

    /// The location suffix that tells `index` apart from the other members:
    /// the file, then `:line` if another member shares the file, then
    /// `:column` if another shares the line too. A key that already names
    /// a file (a file-scoped one, or one nested under it) gets the location
    /// alone, at its end; `KeyForm`'s matching forms drop it there.
    private static func suffix(
        for index: Int,
        among members: [Int],
        in records: [FunctionRecord],
        key: String
    ) -> String {
        let record = records[index]
        let sameFile = members.filter { records[$0].file == record.file }
        let sameLine = sameFile.filter { records[$0].range.start.line == record.range.start.line }
        var suffix = key.contains(" @ ") ? "" : " @ " + record.file
        if sameFile.count > 1 {
            suffix += ":\(record.range.start.line)"
        }
        if sameLine.count > 1 {
            suffix += ":\(record.range.start.column)"
        }
        return suffix
    }
}

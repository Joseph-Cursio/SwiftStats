//
//  FamilyGen.swift
//  SwiftStatsCoreTests
//
//  Snapshots for the families property (`FamilyDraft`): one to four
//  roots, each named from a pool by a drawn letter (so ids don't come in
//  the draft's order) in one of two files, with up to three nested
//  records of up to two of their own; up to two computed properties, each
//  with one to three accessors (`get`, `set`, `willSet`), each accessor
//  in a file of its own drawing, and half the time a function nested in
//  the getter; up to two orphans, nested records whose parent row is left
//  out, each holding one nested record with up to two of its own; and a
//  drawn order for the rows (at most 56 rows, fewer than the 64 order
//  keys, so each row draws its own). Every choice shrinks toward one root
//  in the first file with nothing nested, no property, no orphan.
//

import PropertyBased

/// Generators of snapshots drafted by family.
enum FamilyGen {
    /// The files rows are drawn in.
    static let files = ["Sources/Lib/A.swift", "Sources/Lib/B.swift"]
    /// The letters roots are named by.
    static let letters = ["c", "a", "d", "b"]
    /// The accessor kinds, in the order a property takes them.
    static let accessorKinds = ["get", "set", "willSet"]
    /// How many roots a snapshot has.
    static let rootCount = 1...4
    /// How many nested records a root has (assumed: three, so a family
    /// has three or more members often).
    static let childCount = 0...3
    /// How many nested records a nested record has.
    static let grandchildCount = 0...2
    /// How many computed properties a snapshot has.
    static let propertyCount = 0...2
    /// How many accessors a property has.
    static let accessorCount = 1...3
    /// How many orphans a snapshot has.
    static let orphanCount = 0...2
    /// How many order keys a draw holds: more than the most rows.
    static let orderKeys = 64
    /// The largest order key.
    static let largestOrderKey = 999
    /// The share of getters holding a function.
    static let nestedRate: Float = 0.5

    /// A root's decisions: its letter, file, and nested records' counts.
    static let root = zip(
        Gen<Int>.value(in: letters.indices),
        Gen<Int>.value(in: files.indices),
        Gen<Int>.value(in: grandchildCount).array(of: childCount)
    )

    /// A property's decisions: each accessor's file, and whether the
    /// getter holds a function.
    static let property = zip(Gen<Int>.value(in: files.indices).array(of: accessorCount), Gen.bool(nestedRate))

    /// An orphan's decisions: its file, and how many records its one
    /// nested record holds.
    static let orphan = zip(Gen<Int>.value(in: files.indices), Gen<Int>.value(in: grandchildCount))

    /// A snapshot.
    static let snapshots = zip(
        root.array(of: rootCount),
        property.array(of: propertyCount),
        orphan.array(of: orphanCount),
        Gen<Int>.value(in: 0...largestOrderKey).array(of: orderKeys)
    )
    .map { roots, properties, orphans, keys in
        var entries: [FamilyDraft.Entry] = []
        var rootKeys: [String] = []
        for (index, drawnRoot) in roots.enumerated() {
            let key = "Lib::func r\(letters[drawnRoot.0])\(index)()"
            rootKeys.append(key)
            entries += tree(key: key, parentKey: nil, file: files[drawnRoot.1], children: drawnRoot.2)
        }
        var orphanKeys: [String] = []
        for (index, drawnOrphan) in orphans.enumerated() {
            let parent = "Lib::func gone\(index)()"
            let key = parent + " / func orphan()"
            orphanKeys.append(key)
            rootKeys.append(key)
            entries += tree(key: key, parentKey: parent, file: files[drawnOrphan.0], children: [drawnOrphan.1])
        }
        for (index, drawnProperty) in properties.enumerated() {
            let owner = "Lib::T::var p\(index): Int"
            entries += accessors(of: owner, files: drawnProperty.0, holdsFunction: drawnProperty.1)
        }
        let order = entries.indices.sorted { (keys[$0 % keys.count], $0) < (keys[$1 % keys.count], $1) }
        return FamilyDraft(entries: entries, rootKeys: rootKeys, orphanKeys: orphanKeys, order: order)
    }

    /// The records of a family headed by `key`: it, then its nested
    /// records, one per count in `children`, each with as many of its own.
    static func tree(key: String, parentKey: String?, file: String, children: [Int]) -> [FamilyDraft.Entry] {
        var entries = [entry(key, parentKey: parentKey, file: file, family: key)]
        for (index, count) in children.enumerated() {
            let child = key + " / func n\(index)()"
            entries.append(entry(child, parentKey: key, file: file, family: key))
            entries += (0..<count).map { entry(child + " / func m\($0)()", parentKey: child, file: file, family: key) }
        }
        return entries
    }

    /// The accessors of the property `owner`, one per file in `files`,
    /// with a function nested in the getter when `holdsFunction` is set.
    static func accessors(of owner: String, files drawn: [Int], holdsFunction: Bool) -> [FamilyDraft.Entry] {
        var entries: [FamilyDraft.Entry] = []
        for (index, fileIndex) in drawn.enumerated() {
            let kind = accessorKinds[index]
            let file = files[fileIndex]
            let key = owner + " { \(kind) }"
            let family = owner + "\u{0}" + file
            entries.append(FamilyDraft.Entry(
                key: key,
                kind: .accessor,
                accessorKind: kind,
                file: file,
                parentKey: nil,
                family: family
            ))
            if index == 0, holdsFunction {
                entries.append(entry(key + " / func helper()", parentKey: key, file: file, family: family))
            }
        }
        return entries
    }

    /// A function record's entry.
    static func entry(_ key: String, parentKey: String?, file: String, family: String) -> FamilyDraft.Entry {
        FamilyDraft.Entry(
            key: key,
            kind: .function,
            accessorKind: nil,
            file: file,
            parentKey: parentKey,
            family: family
        )
    }
}

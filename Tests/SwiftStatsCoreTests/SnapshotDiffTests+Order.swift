import Foundation
@testable import SwiftStatsCore
import Testing

/// The order of `diff`'s families (PRD §6.6): by key, then old key, then
/// file, the newer snapshot's or, when removed, the older one's (decided
/// 2026-12-04). A key several families hold can give families that tie
/// on key and old key: added, removed, or matched by body hash. Those
/// that tie on file too keep the order `diff` finds them in: removed in
/// the older snapshot's order, added in the newer one's, then matched in
/// the matcher's (`FamilyMatcher.Result`). That order is never a
/// dictionary's, which changes from run to run.
extension SnapshotDiffTests {
    /// The diff from `old` to `new`, each a stored snapshot of a package
    /// with no functions, with those rows added.
    private static func diff(_ old: [FunctionRow], _ new: [FunctionRow]) throws -> SnapshotDiffReport {
        let directory = try SnapshotHarness.temporaryDirectory("Diff")
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = try SnapshotStore(at: directory.appendingPathComponent("stats.sqlite"))
        let base = try SnapshotHarness.stored(["Sources/Lib/Lib.swift": "struct Bag {}\n"], commit: "c1", in: store)
        try #require(base.functions.isEmpty)
        return SnapshotDiff.diff(SnapshotDiffPBT.adding(old, to: base), SnapshotDiffPBT.adding(new, to: base))
    }

    /// An extension of `Bag` whose property `spread` has `accessor`.
    private static func spread(_ accessor: String) -> String {
        "extension Bag {\n    var spread: Int {\n        \(accessor)\n    }\n}\n"
    }

    /// `change`'s files and statuses, the files without their folder.
    private static func summary(_ change: FamilyChange) -> String {
        let name = { (file: String?) in file.map { String($0.dropFirst("Sources/Lib/".count)) } ?? "-" }
        return "\(name(change.oldFile)) > \(name(change.newFile)) \(change.statuses.map(\.rawValue))"
    }

    @Test("families that tie on key and old key come sorted by file, added, removed or moved")
    func sharedKeyFileOrder() throws {
        let getter = Self.spread("get {\n            let a = 1\n            return a + 1\n        }")
        let setter = Self.spread("set {\n            let b = newValue\n            print(b)\n        }")
        let old = FamilyMatchingTests.rows([
            "Sources/Lib/SplitA.swift": getter,
            "Sources/Lib/SplitB.swift": setter,
            "Sources/Lib/SplitY.swift": Self.spread("get { 3 }")
        ])
        let new = FamilyMatchingTests.rows([
            "Sources/Lib/SplitZ.swift": getter,
            "Sources/Lib/SplitX.swift": setter,
            "Sources/Lib/Added.swift": Self.spread("get { 4 }")
        ])

        let diff = try Self.diff(old, new)

        // Found in the order removed, added, then matched in the older
        // snapshot's order (SplitA, SplitB); a sort by key and old key alone
        // would give Added, SplitY, SplitZ, SplitX.
        #expect(diff.families.map(Self.summary) == [
            "- > Added.swift [\"added\"]",
            "SplitB.swift > SplitX.swift [\"moved\"]",
            "SplitY.swift > - [\"removed\"]",
            "SplitA.swift > SplitZ.swift [\"moved\"]"
        ])
        #expect(Set(diff.families.map(\.key)) == ["Lib::Bag::var spread: Int"])
        #expect(diff.families.map(\.matchedBy) == [nil, .bodyHash, nil, .bodyHash])
        #expect(diff.warnings == [FamilyMatcher.sharedKeyWarning("Lib::Bag::var spread: Int")])
    }

    @Test("families that tie on key, old key and file keep the older snapshot's order, run after run")
    func sharedKeyTieOrder() throws {
        let indices = Array(0..<6)
        let old = indices.flatMap { index in
            FamilyMatchingTests.rows([
                "Sources/Lib/Part\(index).swift": "func f() -> Int {\n    let a = \(index)\n    return a + 1\n}\n"
            ])
        }
        // All six land in one file, in the opposite order, so the newer
        // snapshot's order isn't the older one's. These rows are built by
        // hand: a scan gives one key to records in one file only when
        // `KeyCollisions` gives up.
        let new = old.enumerated().map { offset, row in
            var moved = row
            moved.file = "Sources/Lib/Merged.swift"
            moved.startLine = 100 - offset * 10
            moved.endLine = moved.startLine + 3
            return moved
        }

        let diff = try Self.diff(old, new)

        // Rule 4 matches each by its body hash. A dictionary's order would
        // pass one run in 720, and a sort that isn't stable, or compares
        // with `<=`, would reverse the ties.
        #expect(diff.families.map(Self.summary) == indices.map { "Part\($0).swift > Merged.swift [\"moved\"]" })
        #expect(Set(diff.families.map(\.key)) == ["Lib::func f() -> Int"])
        #expect(Set(diff.families.map(\.matchedBy)) == [.bodyHash])
    }

    @Test("rule 2's matches come in one order run after run, not a dictionary's")
    func fileScopedKeyMatchOrder() {
        let names = ["a", "b", "c", "d", "e", "f"]
        let source = { (name: String) in "private func \(name)() -> Int {\n    1\n}\n" }
        let old = FamilyMatchingTests.rows(Dictionary(uniqueKeysWithValues: names.map { name in
            ("Sources/Lib/Old\(name.uppercased()).swift", source(name))
        }))
        // The newer files are named in the opposite order, but both sides'
        // families still sort by function name, which starts their keys.
        let new = FamilyMatchingTests.rows(Dictionary(uniqueKeysWithValues: names.enumerated().map { offset, name in
            ("Sources/Lib/New\(names.count - offset).swift", source(name))
        }))

        let result = FamilyMatcher.match(old: FunctionFamily.families(old), new: FunctionFamily.families(new))

        // A dictionary's order would pass one run in 720.
        #expect(result.matches.map(\.method) == Array(repeating: .fileScopedKey, count: names.count))
        #expect(result.matches.map(\.old.file) == names.map { "Sources/Lib/Old\($0.uppercased()).swift" })
        #expect(result.removed.isEmpty && result.added.isEmpty)
    }
}

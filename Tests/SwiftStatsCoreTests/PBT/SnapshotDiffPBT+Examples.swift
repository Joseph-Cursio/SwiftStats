//
//  SnapshotDiffPBT+Examples.swift
//  SwiftStatsCoreTests
//
//  P12.7's examples, each calling the self-diff's or the symmetry's
//  shared check: a key two identical families hold, removed and added in
//  a self-diff with a warning naming it; two keys two families hold each,
//  warned of in a self-diff, one's one-line bodies removed and added, the
//  other's distinct two-line bodies matched by their body hashes (decided
//  2026-12-04: PRD §6.6 rule 1 leaves a shared key to the later rules),
//  and with one two-line getter copied to a third file, the copies removed
//  and added and the distinct setter matched; the Samples' T1 runs, which
//  record no build identity, compared in a self-diff of one stored
//  snapshot, so it is empty, as once identified (PRD §6.6); a two-line body
//  renamed, matched by its body hash both ways, beside a one-line body
//  renamed, added and removed both ways (U7); a one-line body renamed and
//  laid out over four lines, matched neither way (B19, as built before U7,
//  matched it the one way), each side named by its own file only; the first
//  rename matched by USR both ways once the index compares; two keys two
//  families hold each only in the newer snapshot, their families added one
//  way and removed the other, and warned of both ways; and two
//  functions grown and the test bundles swapped, each delta and bundle
//  mirrored the other way, the deltas sorted by key. Beside them, an
//  example of two stored snapshots of one such scan, its T1 runs not
//  compared until identified, nor when a diff calls two different runs one
//  snapshot; and an example calling `FamilyMatcher` both ways: a key two
//  families hold only in the newer snapshot, warned of in the same words
//  both ways (decided 2026-12-04: PRD §6.6 rule 1 warns once of a key
//  several records hold on either side).
//

@testable import SwiftStatsCore
import Testing

extension SnapshotDiffPBT {
    /// `stored` with its first function row there twice.
    static func doubled(_ stored: StoredSnapshot) -> StoredSnapshot {
        adding(Array(stored.functions.prefix(1)), to: stored)
    }

    /// `stored` with `rows` after its function rows.
    static func adding(_ rows: [FunctionRow], to stored: StoredSnapshot) -> StoredSnapshot {
        StoredSnapshot(
            id: stored.id,
            info: stored.info,
            reportSchemaVersion: stored.reportSchemaVersion,
            functions: stored.functions + rows,
            findings: stored.findings,
            rollups: stored.rollups,
            history: stored.history,
            familyHistory: stored.familyHistory,
            scanFacts: stored.scanFacts,
            candidates: stored.candidates,
            lawChecks: stored.lawChecks,
            cloneClasses: stored.cloneClasses,
            historyCommits: stored.historyCommits,
            familyChanges: stored.familyChanges,
            couplingPairs: stored.couplingPairs,
            coverage: stored.coverage,
            mutation: stored.mutation,
            index: stored.index,
            build: stored.build,
            deadCode: stored.deadCode,
            executableTargets: stored.executableTargets,
            syntaxCoupling: stored.syntaxCoupling
        )
    }

    /// The outcome of each collector in `diff`, by name.
    static func outcomes(of diff: SnapshotDiffReport) -> [String: ComparisonOutcome] {
        Dictionary(diff.collectors.map { ($0.name, $0.outcome) }) { first, _ in first }
    }

    @Test("a key two identical families hold is removed and added in a self-diff, with a warning naming it")
    func sharedKeySelfDiff() throws {
        let made = try TemporaryStore(Self.storePrefix)
        defer { made.remove() }
        let id = try made.store.save(try DiffSample.shapesCoverage.snapshot())
        let stored = Self.doubled(try made.store.load(id: id))
        let key = try #require(stored.functions.first?.key)

        let diff = SnapshotDiff.diff(stored, stored, sameSnapshot: true)
        let reordered = [SnapshotDiff.diff(stored, Self.reordered(stored, .reversed), sameSnapshot: true)]

        #expect(Self.checkSelfDiff("a doubled row", stored: stored, diff: diff, reordered: reordered))
        #expect(diff.families.map(\.statuses) == [[.added], [.added], [.removed], [.removed]])
        #expect(Set(diff.families.map(\.key)) == [key] && diff.warnings.count == 1)
    }

    @Test("""
        a self-diff warns of each key two families hold, leaves one-line bodies unmatched, \
        and matches distinct bodies of two lines by their body hashes
        """)
    func sharedKeyLaterRules() throws {
        let made = try TemporaryStore(Self.storePrefix)
        defer { made.remove() }
        let stored = try made.store.load(id: try made.store.save(try DiffSample.sharedAccessorKey.snapshot()))
        let (split, spread) = ("Lib::Bag::var split: Int", "Lib::Bag::var spread: Int")
        let families = FunctionFamily.families(stored.functions)
        let held = families.filter { [split, spread].contains($0.id) }

        let diff = SnapshotDiff.diff(stored, stored, sameSnapshot: true)
        let matched = FamilyMatcher.match(old: families, new: families).matches.filter { $0.old.id == spread }

        #expect(Self.checkSelfDiff("shared keys", stored: stored, diff: diff, reordered: []))
        #expect(Self.sharedKeys(of: stored) == [split, spread] && Self.unmatchedSharedKeys(of: stored) == [split])
        #expect(held.map(\.id) == [split, split, spread, spread] && held.map(\.bodyLines) == [1, 1, 2, 2])
        #expect(diff.warnings == [split, spread].map(FamilyMatcher.sharedKeyWarning))
        #expect(diff.families.map(\.key) == [split, split, split, split])
        #expect(matched.map(\.method) == [.bodyHash, .bodyHash] && matched.allSatisfy { $0.old.file == $0.new.file })
    }

    @Test("a self-diff leaves identical copies of a shared key's two-line body unmatched, and matches its distinct one")
    func sharedKeyCopiesSelfDiff() throws {
        let made = try TemporaryStore(Self.storePrefix)
        defer { made.remove() }
        let sample = try made.store.load(id: try made.store.save(try DiffSample.sharedAccessorKey.snapshot()))
        let spread = "Lib::Bag::var spread: Int"
        var copy = try #require(sample.functions.first { $0.key == spread + " { get }" })
        copy.file = "Sources/Lib/SplitC.swift"
        let stored = Self.adding([copy], to: sample)

        let diff = SnapshotDiff.diff(stored, stored, sameSnapshot: true)
        let files = diff.families.filter { $0.key == spread }.compactMap { $0.oldFile ?? $0.newFile }

        #expect(Self.checkSelfDiff("a copied getter", stored: stored, diff: diff, reordered: []))
        #expect(Self.unmatchedSharedKeys(of: stored) == ["Lib::Bag::var split: Int", spread])
        #expect(files.sorted() == ["Sources/Lib/SplitA.swift", "Sources/Lib/SplitA.swift", copy.file, copy.file])
        #expect(diff.warnings.filter { $0 == FamilyMatcher.sharedKeyWarning(spread) }.count == 1)
    }

    @Test("a self-diff of the Samples' T1 runs, recording no build identity, compares them and is empty")
    func unknownIdentitySelfDiff() throws {
        let made = try TemporaryStore(Self.storePrefix)
        defer { made.remove() }
        let plain = try made.store.load(id: try made.store.save(try DiffSample.indexCarry.snapshot()))
        let identified = try made.store.load(id: try made.store.save(try DiffSample.indexCarryIdentified.snapshot()))

        let plainDiff = SnapshotDiff.diff(plain, plain, sameSnapshot: true)
        let identifiedDiff = SnapshotDiff.diff(identified, identified, sameSnapshot: true)

        #expect(Self.checkSelfDiff("unidentified", stored: plain, diff: plainDiff, reordered: []))
        #expect(Self.checkSelfDiff("identified", stored: identified, diff: identifiedDiff, reordered: []))
        #expect(plain.info.collectors.contains { $0.name == BuildAdapter.name && $0.identity == nil })
        for (diff, subject) in [(plainDiff, "unidentified"), (identifiedDiff, "identified")] {
            let outcomes = Self.outcomes(of: diff)
            let tier = [BuildAdapter.name, IndexAdapter.name, PeripheryAdapter.name].map { outcomes[$0] }
            #expect(tier == [.compared, .compared, .compared] && diff.isEmpty, "\(subject)")
        }
    }

    @Test("two stored snapshots of one scan, recording no build identity, don't compare its T1 runs until identified")
    func unknownIdentityDistinctSnapshots() throws {
        let made = try TemporaryStore(Self.storePrefix)
        defer { made.remove() }
        let plain = try DiffSample.indexCarry.snapshot()
        let first = try made.store.load(id: try made.store.save(plain))
        let second = try made.store.load(id: try made.store.save(plain))
        let identified = try DiffSample.indexCarryIdentified.snapshot()
        let older = try made.store.load(id: try made.store.save(identified))
        let newer = try made.store.load(id: try made.store.save(identified))

        let plainDiff = SnapshotDiff.diff(first, second)
        let identifiedDiff = SnapshotDiff.diff(older, newer)

        #expect(first.id != second.id && first.info == second.info)
        let build = plainDiff.collectors.first { $0.name == BuildAdapter.name }
        #expect(build?.outcome == .notComparable && build?.reason == "a build identity is unknown")
        let index = plainDiff.collectors.first { $0.name == IndexAdapter.name }
        #expect(index?.outcome == .notComparable && plainDiff.isEmpty == false)
        #expect(Self.outcomes(of: identifiedDiff)[IndexAdapter.name] == .compared && identifiedDiff.isEmpty)
        // A same-snapshot flag on two different runs is ignored.
        let misflagged = SnapshotDiff.diff(first, older, sameSnapshot: true)
        #expect(Self.outcomes(of: misflagged)[IndexAdapter.name] == .notComparable)
    }

    @Test("a two-line body renamed matches by its body hash both ways, and a one-line body renamed doesn't (U7)")
    func renameMirrors() throws {
        let made = try TemporaryStore(Self.storePrefix)
        defer { made.remove() }
        let older = try made.store.load(id: try made.store.save(try DiffSample.indexCarry.snapshot()))
        let newer = try made.store.load(id: try made.store.save(try DiffSample.indexCarryRenamed.snapshot()))

        let forward = SnapshotDiff.diff(older, newer)
        let backward = SnapshotDiff.diff(newer, older)

        let sides = Sides(older: older, newer: newer)
        #expect(Self.checkSymmetry("renamed", sides: sides, forward: forward, backward: backward, reordered: []))
        #expect(forward.families.contains { change in
            change.oldKey == "Lib::Box::func open() -> Int" && change.key == "Lib::Box::func opened() -> Int"
                && change.matchedBy == .bodyHash
        })
        #expect(forward.families.contains { $0.key == "Lib::func three()" && $0.statuses == [.added] })
    }

    @Test("a one-line body renamed and laid out over four lines matches by its body hash neither way (U7)")
    func reflowedRenameMirrors() throws {
        let made = try TemporaryStore(Self.storePrefix)
        defer { made.remove() }
        let older = try made.store.load(id: try made.store.save(try DiffSample.shapesCoverage.snapshot()))
        let newer = try made.store.load(id: try made.store.save(try DiffSample.shapesReflowed.snapshot()))

        let forward = SnapshotDiff.diff(older, newer)
        let backward = SnapshotDiff.diff(newer, older)

        let sides = Sides(older: older, newer: newer)
        #expect(Self.checkSymmetry("reflowed", sides: sides, forward: forward, backward: backward, reordered: []))
        #expect(forward.families.contains { $0.key == "Lib::Bag::func sum() -> Int" && $0.statuses == [.added] })
        #expect(backward.families.contains { $0.key == "Lib::Bag::func total() -> Int" && $0.statuses == [.added] })
        #expect((forward.families + backward.families).allSatisfy { $0.matchedBy != .bodyHash })
        let named: Set = ["Lib::Bag::func sum() -> Int", "Lib::Bag::func total() -> Int"]
        let lib = DiffSample.shapesLibPath
        let files = forward.families.filter { named.contains($0.key) }.map { [$0.oldFile, $0.newFile] }
        #expect(files == [[nil, lib], [lib, nil]])
    }

    @Test("with the index compared, the rename matches by USR both ways")
    func usrRenameMirrors() throws {
        let made = try TemporaryStore(Self.storePrefix)
        defer { made.remove() }
        let older = try made.store.load(id: try made.store.save(try DiffSample.indexCarryIdentified.snapshot()))
        let newer = try made.store.load(id: try made.store.save(try DiffSample.indexCarryRenamedIdentified.snapshot()))

        let forward = SnapshotDiff.diff(older, newer)
        let backward = SnapshotDiff.diff(newer, older)

        let sides = Sides(older: older, newer: newer)
        #expect(Self.checkSymmetry("identified", sides: sides, forward: forward, backward: backward, reordered: []))
        #expect(forward.families.contains { $0.key == "Lib::Box::func opened() -> Int" && $0.matchedBy == .usr })
        #expect(backward.families.contains { $0.key == "Lib::Box::func open() -> Int" && $0.matchedBy == .usr })
    }

    @Test("two keys two families hold only in the newer snapshot mirror their families and warnings both ways")
    func newerOnlySharedKeyMirrors() throws {
        let made = try TemporaryStore(Self.storePrefix)
        defer { made.remove() }
        let older = try made.store.load(id: try made.store.save(try DiffSample.shapesCoverage.snapshot()))
        let newer = try made.store.load(id: try made.store.save(try DiffSample.sharedAccessorKey.snapshot()))

        let forward = SnapshotDiff.diff(older, newer)
        let backward = SnapshotDiff.diff(newer, older)

        let sides = Sides(older: older, newer: newer)
        #expect(Self.checkSymmetry("shared key", sides: sides, forward: forward, backward: backward, reordered: []))
        let keys = Self.sharedKeys(of: newer).sorted()
        #expect(keys.count == 2 && Self.sharedKeys(of: older).isEmpty)
        #expect(forward.warnings == keys.map(FamilyMatcher.sharedKeyWarning) && backward.warnings == forward.warnings)
        for key in keys {
            #expect(forward.families.filter { $0.key == key }.map(\.statuses) == [[.added], [.added]])
            #expect(backward.families.filter { $0.key == key }.map(\.statuses) == [[.removed], [.removed]])
        }
    }

    @Test("a key two families hold only in the newer snapshot matches nothing either way, and is warned of both ways")
    func newerOnlySharedKeyWarned() {
        let other = "func g() -> Int {\n    let b = 2\n    return b + 1\n}\n"
        let twoLines = "func f() -> Int {\n    let a = 1\n    return a\n}\n"
        let older = FunctionFamily.families(FamilyMatchingTests.rows(["Sources/Lib/A.swift": other]))
        let newer = FunctionFamily.families(FamilyMatchingTests.rows([
            "Sources/Lib/A.swift": other + twoLines,
            "Sources/Lib/B.swift": "\n\n" + twoLines
        ]))
        let warning = "key held by several records, left to the later rules: Lib::func f() -> Int"

        let forward = FamilyMatcher.match(old: older, new: newer)
        let backward = FamilyMatcher.match(old: newer, new: older)

        #expect(forward.matches.map(\.new.id) == ["Lib::func g() -> Int"])
        #expect(backward.matches.map(\.old.id) == forward.matches.map(\.new.id))
        #expect(forward.added.map(\.id).sorted() == backward.removed.map(\.id).sorted())
        #expect(forward.added.count == 2 && backward.warnings == [warning])
        #expect(forward.warnings == [warning])
    }

    @Test("two functions grown and the test bundles swapped mirror each delta and bundle the other way, in key order")
    func grownMirrors() throws {
        let made = try TemporaryStore(Self.storePrefix)
        defer { made.remove() }
        let older = try made.store.load(id: try made.store.save(try DiffSample.shapesCoverage.snapshot()))
        let newer = try made.store.load(id: try made.store.save(try DiffSample.shapesGrown.snapshot()))

        let forward = SnapshotDiff.diff(older, newer)
        let backward = SnapshotDiff.diff(newer, older)

        let sides = Sides(older: older, newer: newer)
        #expect(Self.checkSymmetry("grown", sides: sides, forward: forward, backward: backward, reordered: []))
        let grown = ["Kit::func kit() -> Int", "Lib::Bag::func total() -> Int"]
        #expect(forward.functions.map(\.key) == grown && backward.functions.map(\.key) == grown)
        #expect(forward.rollups.isEmpty == false)
        #expect(forward.bundles?.added == DiffSample.grownBundles && forward.bundles?.removed == ["LibTests"])
    }
}

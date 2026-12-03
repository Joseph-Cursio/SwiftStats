//
//  FunctionIdentityPBT+Families.swift
//  SwiftStatsCoreTests
//
//  The families property: `FunctionFamily.families` on rows drafted by
//  family (`FamilyGen`), not collected, so it meets orphans, functions
//  nested in accessors and properties split across files, which scans of
//  the fixtures don't give: each root and each orphan heads its family
//  (decided 2026-12-01), a computed property's accessors in one file form
//  a rootless family named by the property, members and families come in
//  their documented order. Its check, its classes, the property, its
//  examples (an orphan, a getter holding a function, two families in one
//  file given in reverse order), and a meta-test feeding planted defects'
//  output to the check. It parses nothing.
//

import PropertyBased
@testable import SwiftStatsCore
import Testing

/// The families property: families follow their roots.
extension FunctionIdentityPBT {
    /// The families property's base runs, over the engine's 100: a draw
    /// builds at most 56 rows and groups them in well under a millisecond.
    /// The rarest class, a property split across files, came in 352 of
    /// `FamilyGenTests`' 1,000 draws; design D14: `(1 - 0.352)^300`, about
    /// 10^-56, is the chance a run misses it.
    static let familyRuns = 300
    /// What the tally counts for an orphan.
    static let orphanRecord = "an orphan"
    /// What it counts for a function nested in an accessor.
    static let accessorFunction = "a function nested in an accessor"
    /// What it counts for rows in both files.
    static let severalFiles = "rows in several files"
    /// What it counts for three or more families.
    static let severalFamilies = "three or more families"
    /// What it counts for a family of three or more members.
    static let largeFamily = "a family of three or more members"
    /// What it counts for a property whose accessors are in two files.
    static let splitProperty = "a property split across files"
    /// The fewest families, or members of one family, counted as many.
    static let manyMembers = 3
    /// The classes the property must reach.
    static let familyAntecedents = [
        orphanRecord, accessorFunction, severalFiles, severalFamilies, largeFamily, splitProperty
    ]

    /// The classes `draft` falls in.
    static func familyLabels(of draft: FamilyDraft) -> [String] {
        let expected = draft.expected
        let accessorFiles = Dictionary(grouping: draft.entries.filter { $0.kind == .accessor }) { entry in
            FamilyDraft.ownerKey(of: entry)
        }
        .mapValues { Set($0.map(\.file)) }
        let inAccessor = draft.entries.contains { $0.kind == .function && $0.parentKey?.hasSuffix(" }") == true }
        return [
            (draft.orphanKeys.isEmpty == false, orphanRecord),
            (inAccessor, accessorFunction),
            (Set(draft.entries.map(\.file)).count > 1, severalFiles),
            (expected.count >= manyMembers, severalFamilies),
            (expected.contains { $0.members.count >= manyMembers }, largeFamily),
            (accessorFiles.values.contains { $0.count > 1 }, splitProperty)
        ]
        .filter(\.0)
        .map(\.1)
    }

    /// Summaries of `families`, as the property compares them.
    static func summaries(of families: [FunctionFamily]) -> [FamilyDraft.Summary] {
        families.map { family in
            FamilyDraft.Summary(
                id: family.id,
                root: family.root?.key,
                members: family.members.map(\.key),
                file: family.file
            )
        }
    }

    /// Whether `families`, summaries of `FunctionFamily.families` of
    /// `draft`'s rows, are the draft's families: the same ids, roots,
    /// files and members, in order. Records an issue for each that fails.
    static func checkFamilies(_ draft: FamilyDraft, families: [FamilyDraft.Summary]) -> Bool {
        let expected = draft.expected
        let missing = expected.filter { families.contains($0) == false }
        let extra = families.filter { expected.contains($0) == false }
        return holds(
            [
                (missing.isEmpty, "loses the families \(missing)"),
                (extra.isEmpty, "makes the families \(extra)"),
                (
                    missing.isEmpty == false || extra.isEmpty == false || families == expected,
                    "orders the families \(families.map(\.id)), not \(expected.map(\.id))"
                )
            ],
            subject: "grouping \(draft.testDescription)"
        )
    }

    /// A draft of `entries` in their order.
    static func familyDraft(_ entries: [FamilyDraft.Entry], orphans: [String]) -> FamilyDraft {
        let roots = entries.filter { $0.family == $0.key }.map(\.key)
        return FamilyDraft(entries: entries, rootKeys: roots, orphanKeys: orphans, order: Array(entries.indices))
    }

    // MARK: Families

    /// Invariant: the families of a snapshot's rows are one per root and
    /// per orphan, holding it and its nested records, and one per
    /// computed property and file, rootless, named by the property's key;
    /// members sorted by key and line, families by id, file and line.
    /// Why it holds: PRD §6.6 (a family is a function record with its
    /// nested functions and accessors, or a property's accessors);
    /// `FunctionFamily`'s doc comments (decided 2026-12-01: a record whose
    /// parent key names no row is its own family's root).
    /// Why it might not: the rows are drafted, so they hold shapes a scan
    /// of the fixtures doesn't give (orphans, a property's accessors in two
    /// files); keys are distinct, as `KeyCollisions` makes them (assumed),
    /// and parent links form no cycle (a collector writes a parent before
    /// its children). At most four roots, three nested records of two
    /// each, two properties and two orphans (assumed: enough for families
    /// of three or more members and three or more families).
    /// Oracle: the generating model; planted defects: an accessor heading
    /// its family, an orphan left rootless (the rule before the decision),
    /// a function nested in a getter heading the property's family, and
    /// families out of order, each detected.
    /// Tier: Strict (stop-ship).
    @Test(
        """
        a snapshot's families are its roots and orphans with their nested records, and its properties' accessors \
        by file
        """,
        .timeLimit(PBTBudget.timeLimit)
    )
    func familiesFollowTheirRoots() async {
        let latch = FirstFailureLatch()
        let tally = AntecedentTally()
        await propertyCheck(count: PBTBudget.runs(Self.familyRuns), input: FamilyGen.snapshots) { draft in
            PBTTrace.note(draft)
            Self.familyLabels(of: draft).forEach(tally.fire)
            let families = Self.summaries(of: FunctionFamily.families(draft.rows))
            if Self.checkFamilies(draft, families: families) == false {
                PBTTrace.firstFailure(draft, latch: latch)
            }
        }
        tally.report()
        tally.requireFired(Self.familyAntecedents, unlessFailed: latch, sourceLocation: #_sourceLocation)
    }

    @Test("an orphan heads its family, with its nested record")
    func orphanHeadsFamily() {
        let draft = Self.familyDraft(
            FamilyGen.tree(
                key: "Lib::func gone0() / func orphan()",
                parentKey: "Lib::func gone0()",
                file: FamilyGen.files[0],
                children: [0]
            ),
            orphans: ["Lib::func gone0() / func orphan()"]
        )

        #expect(Self.checkFamilies(draft, families: Self.summaries(of: FunctionFamily.families(draft.rows))))
        #expect(draft.expected.map(\.root) == ["Lib::func gone0() / func orphan()"])
    }

    @Test("a getter holding a function and a setter in one file form one rootless family named by the property")
    func getterWithFunction() {
        let draft = Self.familyDraft(
            FamilyGen.accessors(of: "Lib::T::var p0: Int", files: [0, 0], holdsFunction: true),
            orphans: []
        )

        #expect(Self.checkFamilies(draft, families: Self.summaries(of: FunctionFamily.families(draft.rows))))
        #expect(draft.expected.map(\.id) == ["Lib::T::var p0: Int"])
        #expect(draft.expected.first?.members.count == 3)
    }

    @Test("two families in one file, given in reverse order, come sorted by id")
    func reversedFamiliesSorted() {
        let file = FamilyGen.files[0]
        let entries = FamilyGen.tree(key: "Lib::func rb1()", parentKey: nil, file: file, children: [1])
            + FamilyGen.tree(key: "Lib::func ra0()", parentKey: nil, file: file, children: [])
        let draft = FamilyDraft(
            entries: entries,
            rootKeys: ["Lib::func rb1()", "Lib::func ra0()"],
            orphanKeys: [],
            order: Array(entries.indices.reversed())
        )

        #expect(Self.checkFamilies(draft, families: Self.summaries(of: FunctionFamily.families(draft.rows))))
        #expect(draft.expected.map(\.id) == ["Lib::func ra0()", "Lib::func rb1()"])
    }

    @Test("planted defects' families fail the families property's law")
    func familyDefectsDetected() {
        let file = FamilyGen.files[0]
        let orphan = FamilyGen.tree(
            key: "Lib::func gone0() / func orphan()",
            parentKey: "Lib::func gone0()",
            file: file,
            children: []
        )
        let entries = orphan
            + FamilyGen.accessors(of: "Lib::T::var p0: Int", files: [0], holdsFunction: true)
            + FamilyGen.tree(key: "Lib::func ra0()", parentKey: nil, file: file, children: [])
        let draft = Self.familyDraft(entries, orphans: ["Lib::func gone0() / func orphan()"])
        let expected = draft.expected
        let getter = "Lib::T::var p0: Int { get }"
        let helper = getter + " / func helper()"
        let rewritten = { (transform: (FamilyDraft.Summary) -> FamilyDraft.Summary) in expected.map(transform) }

        #expect(Self.checkFamilies(draft, families: expected))
        PlantedDefect.expectDetected("an accessor heading its family", sourceLocation: #_sourceLocation) {
            Self.checkFamilies(draft, families: rewritten { family in
                family.root == nil ? FamilyDraft.Summary(id: getter, root: getter, members: family.members, file: file)
                    : family
            })
        }
        PlantedDefect.expectDetected("an orphan left rootless", sourceLocation: #_sourceLocation) {
            Self.checkFamilies(draft, families: rewritten { family in
                FamilyDraft.Summary(id: family.id, root: nil, members: family.members, file: family.file)
            })
        }
        PlantedDefect.expectDetected("a function in a getter heading the family", sourceLocation: #_sourceLocation) {
            Self.checkFamilies(draft, families: rewritten { family in
                family.root == nil ? FamilyDraft.Summary(id: helper, root: helper, members: family.members, file: file)
                    : family
            })
        }
        PlantedDefect.expectDetected("families out of order", sourceLocation: #_sourceLocation) {
            Self.checkFamilies(draft, families: expected.reversed())
        }
    }
}

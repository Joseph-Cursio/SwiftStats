//
//  FunctionIdentityPBT+Collisions.swift
//  SwiftStatsCoreTests
//
//  P4.7: `KeyCollisions.resolve` on structurally valid records
//  (`RecordGen`) gives unique keys, changes nothing but keys, renames every
//  record whose key was shared, leaves unique input untouched, is
//  idempotent with no warnings the second time, points every child at its
//  parent's new key, keeps each key's matching form (`KeyForm.withoutFile`,
//  B11), and warns of every shared key verbatim, as it was when it
//  collided, which `USRJoin` reads back by appending each member's
//  location. A key whose members a parent's rename changed first is
//  exempt: it is warned under its new key, or not at all when the
//  parent's warning covers it. Its check, its classes, the
//  property, its examples (siblings under a file-scoped parent, a
//  collision that renames a key onto a file-scoped twin, and unique
//  input), and a meta-test that feeds planted defects' output to the
//  check. The longest suffixes are pinned in `+Locations`, and where
//  resolving gives up in `+Rounds`.
//

import Foundation
import PropertyBased
@testable import SwiftStatsCore
import Testing

/// P4.7: key collisions resolved.
extension FunctionIdentityPBT {
    /// P4.7's base runs. A case builds at most 54 records from decisions
    /// and resolves them twice, well under a millisecond (measured in the
    /// hardening PR, with `RecordGen`'s crowd: 200 runs take about 0.1 s
    /// with `--no-parallel`), and reads no file, so D4's 25 for corpus
    /// relations doesn't apply. The rarest required classes fire in 110
    /// and 164 of `RecordGenTests`'s 1,000
    /// cases (keys unique; twins on one line renamed twice, which needs
    /// `RecordGen`'s crowd); design D14: `(1 - 0.11)^200`, about
    /// 8 * 10^-11, is the chance a run of 200 misses the rarer, where the
    /// engine's 100 would leave about 9 * 10^-6.
    static let collisionRuns = 200
    /// What P4.7's tally counts when a warning names a key no input record
    /// holds: a collision among keys an earlier round made (a renamed
    /// parent's children, or a key renamed onto a file-scoped twin).
    static let laterRound = "a collision in a later round"
    /// How many `:number` groups `KeyForm` dropped after a file part
    /// before B11's fix, as the planted defect drops them.
    static let locationGroupsBeforeB11 = 2

    /// The drafts of a private `run()` with two `help()` children (one with
    /// a child of its own, the other on the line of a third child), and a
    /// `put(_:)` in each file outside a file scope.
    static let siblingDrafts = [
        RecordDraft(file: 0, declaration: 0, isFileScoped: true, hash: 1, sharesLine: false, children: [
            RecordDraft(declaration: 0, hash: 0, sharesLine: false, children: [
                RecordDraft(declaration: 0, hash: 0, sharesLine: false, children: [])
            ]),
            RecordDraft(declaration: 1, hash: 0, sharesLine: false, children: []),
            RecordDraft(declaration: 0, hash: 1, sharesLine: true, children: [])
        ]),
        RecordDraft(file: 0, declaration: 1, isFileScoped: false, hash: 0, sharesLine: false, children: []),
        RecordDraft(file: 1, declaration: 1, isFileScoped: false, hash: 0, sharesLine: false, children: [])
    ]

    /// The matching form of `key`, a record's key in `file` as
    /// `RecordGen` builds it, by the PRD's rule (§6.6 rule 2) rather than
    /// by `KeyForm`: such a key names its file at most once and holds no
    /// collision location, so the form is the key without ` @ <file>`.
    static func expectedForm(of key: String, file: String) -> String {
        key.replacingOccurrences(of: RecordGen.fileMarker + file, with: "")
    }

    /// Whether `resolved`, `KeyCollisions.resolve` of `input`'s records,
    /// `forms`, `KeyForm.withoutFile` of each resolved key, and `again`,
    /// `KeyCollisions.resolve` of the resolved records, keep P4.7's law:
    /// the records changed in their keys alone, none shared, each shared
    /// one renamed, unique input untouched and unwarned, nothing renamed or
    /// warned again, each child keyed under its parent's new key and
    /// pointing at it, each matching form the PRD's, each key naming its
    /// file at most once (the `KeyForm` header: a file-scoped key, and every
    /// key nested under one, carries ` @ <file>`, and `KeyCollisions`
    /// gives a key that already names a file the location alone), and
    /// each shared key warned of verbatim unless an ancestor of a member
    /// holds a shared key too, the warnings in key order, once each,
    /// naming no file. Records an issue for each clause that fails.
    static func checkCollisions(
        _ input: RecordCase,
        resolved: (records: [FunctionRecord], warnings: [ScanWarning]),
        forms: [String],
        again: (records: [FunctionRecord], warnings: [ScanWarning])
    ) -> Bool {
        let old = input.records
        let new = resolved.records
        guard new.count == old.count, forms.count == old.count else {
            return holds(
                [(false, "gives \(new.count) records and \(forms.count) forms, not \(old.count)")],
                subject: "resolving \(input.testDescription)"
            )
        }
        let shared = RecordGen.sharedKeys(of: old)
        let indices = Array(old.indices)
        let changed = indices.filter { index in
            new[index].replacingKeys(key: old[index].key, parentKey: old[index].parentKey) != old[index]
        }
        let left = RecordGen.sharedKeys(of: new).map(\.key)
        let kept = shared.flatMap(\.members).filter { new[$0].key == old[$0].key }
        let strays = indices.filter { index in
            guard let parent = input.parents[index] else {
                return false
            }
            return new[index].parentKey != new[parent].key
                || new[index].key.hasPrefix(new[parent].key + RecordGen.segmentSeparator) == false
        }
        let reformed = indices.filter { forms[$0] != expectedForm(of: old[$0].key, file: old[$0].file) }
        let twiceFiled = indices.filter { new[$0].key.ranges(of: RecordGen.fileMarker).count > 1 }
        let messages = resolved.warnings.map(\.message)
        let unwarned = unwarnedKeys(of: input, shared: shared, warnings: resolved.warnings)
        let wellFormed = messages == Array(Set(messages)).sorted()
            && resolved.warnings.allSatisfy { $0.file == nil && $0.message.hasPrefix(KeyCollisions.warningLead) }
        let names = { (list: [Int]) in list.map { new[$0].key }.joined(separator: "; ") }
        return holds(
            [
                (changed.isEmpty, "changes more than the keys of [\(names(changed))]"),
                (left.isEmpty, "leaves the keys [\(left.joined(separator: "; "))] shared"),
                (kept.isEmpty, "keeps the shared keys of [\(names(kept))]"),
                (shared.isEmpty == false || (new == old && messages.isEmpty), "changes unique input or warns"),
                (again.records == new, "renames again, to [\(again.records.map(\.key).joined(separator: "; "))]"),
                (again.warnings.isEmpty, "warns again: \(again.warnings.map(\.message))"),
                (strays.isEmpty, "leaves [\(names(strays))] off their parent's new key"),
                (reformed.isEmpty, "changes the matching forms of [\(names(reformed))]: \(reformed.map { forms[$0] })"),
                (twiceFiled.isEmpty, "names a file twice in [\(names(twiceFiled))]"),
                (unwarned.isEmpty, "leaves the shared keys [\(unwarned.joined(separator: "; "))] unwarned"),
                (wellFormed, "warns out of key order, twice for one key, or naming a file: \(messages)")
            ],
            subject: "resolving \(input.testDescription)"
        )
    }

    /// The keys of `shared`, those `input`'s records share, that
    /// `warnings` don't name verbatim, though no ancestor of a member holds
    /// a shared key (which would rename the member first, so its collision
    /// would be warned under its new key or covered by the ancestor's
    /// warning). Verbatim, because `USRJoin` finds a collision's members by
    /// appending their locations to the warned key: a warning that names a
    /// member's new key instead loses the collision.
    static func unwarnedKeys(
        of input: RecordCase,
        shared: [(key: String, members: [Int])],
        warnings: [ScanWarning]
    ) -> [String] {
        let warned = Set(warnings.map { String($0.message.dropFirst(KeyCollisions.warningLead.count)) })
        let renamedAbove = Set(shared.flatMap(\.members).filter { hasSharedAncestor($0, in: input, shared: shared) })
        return shared.filter { group in
            group.members.contains(where: renamedAbove.contains) == false && warned.contains(group.key) == false
        }
        .map(\.key)
    }

    /// The warnings a resolver that names a member's new key in place of
    /// the key that collided would give for `input`, resolved to
    /// `resolved`: one per key of `shared` whose members no shared key
    /// above renamed, naming its first member's resolved key.
    static func warningsNamingNewKeys(
        of input: RecordCase,
        shared: [(key: String, members: [Int])],
        resolved: [FunctionRecord]
    ) -> [ScanWarning] {
        let renamedAbove = Set(shared.flatMap(\.members).filter { hasSharedAncestor($0, in: input, shared: shared) })
        let keys = shared.filter { $0.members.contains(where: renamedAbove.contains) == false }
            .compactMap { $0.members.first.map { resolved[$0].key } }
        return Set(keys).sorted().map { ScanWarning(file: nil, message: KeyCollisions.warningLead + $0) }
    }

    /// Whether some ancestor of record `index` of `input` holds one of the
    /// `shared` keys, so a collision above it may rename it first, and its
    /// own key's collision be warned under the new key or not at all.
    static func hasSharedAncestor(
        _ index: Int,
        in input: RecordCase,
        shared: [(key: String, members: [Int])]
    ) -> Bool {
        let sharedMembers = Set(shared.flatMap(\.members))
        var ancestor = input.parents[index]
        while let current = ancestor {
            if sharedMembers.contains(current) {
                return true
            }
            ancestor = input.parents[current]
        }
        return false
    }

    /// The classes `input`, whose resolution warned `warnings`, falls in,
    /// for P4.7's tally: the generator's, and whether a collision came in
    /// a later round.
    static func collisionLabels(of input: RecordCase, warnings: [ScanWarning]) -> [String] {
        let keys = Set(input.records.map(\.key))
        let later = warnings.contains { warning in
            keys.contains(String(warning.message.dropFirst(KeyCollisions.warningLead.count))) == false
        }
        return (RecordGen.labels(of: input) + (later ? [laterRound] : [])).sorted()
    }

    /// `key`'s matching form as `KeyForm.withoutFile` read it before B11's
    /// fix: a location dropped only right after ` @ <file>`.
    static func formBeforeB11(_ key: String, file: String) -> String {
        guard let marker = key.range(of: RecordGen.fileMarker + file) else {
            return key
        }
        var rest = key[marker.upperBound...]
        for _ in 0..<locationGroupsBeforeB11 where rest.first == ":" {
            let digits = rest.dropFirst().prefix { $0.isASCII && $0.isNumber }
            rest = digits.isEmpty ? rest : rest.dropFirst(1 + digits.count)
        }
        return String(key[..<marker.lowerBound] + rest)
    }

    // MARK: P4.7

    /// Invariant: resolving structurally valid records gives unique keys,
    /// renames every record whose key was shared and changes nothing but
    /// keys, leaves unique input untouched, warns in key order of every
    /// shared key verbatim (unless a shared key above a member renamed it
    /// first), is idempotent with no warnings the second time,
    /// points every child at its parent's new key, keeps each key's
    /// matching form, and names a file at most once in each key.
    /// Why it holds: PRD §6.1 (keys are unique; colliding keys get the
    /// file, then the line, then the column) and §6.6 rule 2 (the matching
    /// form drops ` @ <file>` and any collision location); the
    /// `KeyCollisions` and `RenamingState` docs (descendants follow their
    /// parent's new key; one warning per key that collided, as it was
    /// when it did).
    /// Why it might not: two records at one file, line and column get
    /// identical suffixes every round, and keys that already look suffixed
    /// can need more than four rounds; both give up with keys still shared
    /// (pinned in `+Rounds`). `RecordGen` draws distinct starts and plain keys
    /// (assumed bound). B19 doesn't apply: body lines are the hash's.
    /// Oracle: postconditions, the matching form from the PRD's rule;
    /// planted defects: the column left out of a suffix, parent keys not
    /// followed, one round only, B11's old `KeyForm`, warnings naming a
    /// member's new key (detected in calibration), stale parent keys,
    /// B11's old form, a member keeping its key, warnings naming a
    /// member's new key, a child renamed before its parent so its key
    /// names the file twice (meta-tests); the matching form keeping the
    /// location right after the file part (SwiftMutator's KeyForm 102:36,
    /// 106:37 and 106:42, which show only on twins on one line renamed
    /// twice, `RecordGen`'s crowd, each detected in 20 of 20 runs in the
    /// hardening PR, and the four-roots example in `+Locations`).
    /// Tier: Strict (stop-ship).
    @Test(
        "resolving key collisions gives unique keys, follows parents, keeps matching forms and is idempotent",
        .timeLimit(PBTBudget.timeLimit)
    )
    func collisionsResolve() async {
        let latch = FirstFailureLatch()
        let tally = AntecedentTally()
        await propertyCheck(count: PBTBudget.runs(Self.collisionRuns), input: RecordGen.cases) { input in
            PBTTrace.note(input)
            let resolved = KeyCollisions.resolve(input.records)
            let forms = resolved.records.map { KeyForm.withoutFile($0.key, file: $0.file) }
            let again = KeyCollisions.resolve(resolved.records)
            Self.collisionLabels(of: input, warnings: resolved.warnings).forEach(tally.fire)
            if Self.checkCollisions(input, resolved: resolved, forms: forms, again: again) == false {
                PBTTrace.firstFailure(input, latch: latch)
            }
        }
        tally.report()
        tally.requireFired(
            [
                RecordGen.uniqueKeys, RecordGen.acrossFiles, RecordGen.nestedUnderFile, RecordGen.oneLine,
                RecordGen.withChildren, RecordGen.twiceRenamedTwins, Self.laterRound
            ],
            unlessFailed: latch,
            sourceLocation: #_sourceLocation
        )
    }

    @Test("siblings sharing a key under a file-scoped parent resolve to keys whose matching form is unchanged")
    func fileScopedSiblingsResolve() {
        let input = RecordCase(drafts: Self.siblingDrafts)
        let resolved = KeyCollisions.resolve(input.records)
        let forms = resolved.records.map { KeyForm.withoutFile($0.key, file: $0.file) }
        let again = KeyCollisions.resolve(resolved.records)
        let root = "Lib::func run() @ Sources/Lib/Shelf.swift"

        #expect(Self.checkCollisions(input, resolved: resolved, forms: forms, again: again))
        #expect(resolved.records.map(\.key) == [
            root,
            root + " / func help():2",
            root + " / func help():2 / func deep()",
            root + " / func help(_: Int)",
            root + " / func help():5",
            "Lib::func put(_: Int) -> Int @ Sources/Lib/Shelf.swift",
            "Lib::func put(_: Int) -> Int @ Sources/Lib/Store.swift"
        ])
        #expect(resolved.warnings.map(\.message) == [
            KeyCollisions.warningLead + "Lib::func put(_: Int) -> Int",
            KeyCollisions.warningLead + root + " / func help()"
        ])
        #expect(forms[2] == "Lib::func run() / func help() / func deep()")
    }

    @Test("a key renamed onto a file-scoped twin collides again, and children follow both renames")
    func renamedOntoTwin() {
        let drafts = [
            RecordDraft(file: 0, declaration: 0, isFileScoped: false, hash: 2, sharesLine: false, children: [
                RecordDraft(declaration: 0, hash: 0, sharesLine: false, children: [])
            ]),
            RecordDraft(file: 1, declaration: 0, isFileScoped: false, hash: 0, sharesLine: false, children: []),
            RecordDraft(file: 0, declaration: 0, isFileScoped: true, hash: 2, sharesLine: false, children: [
                RecordDraft(declaration: 0, hash: 0, sharesLine: false, children: [])
            ])
        ]
        let input = RecordCase(drafts: drafts)
        let resolved = KeyCollisions.resolve(input.records)
        let forms = resolved.records.map { KeyForm.withoutFile($0.key, file: $0.file) }
        let again = KeyCollisions.resolve(resolved.records)
        let shelf = "Lib::func run() @ Sources/Lib/Shelf.swift"

        #expect(Self.checkCollisions(input, resolved: resolved, forms: forms, again: again))
        #expect(resolved.records.map(\.key) == [
            shelf + ":1", shelf + ":1 / func help()", "Lib::func run() @ Sources/Lib/Store.swift",
            shelf + ":5", shelf + ":5 / func help()"
        ])
        #expect(resolved.warnings.map(\.message) == [
            KeyCollisions.warningLead + "Lib::func run()", KeyCollisions.warningLead + shelf
        ])
    }

    @Test("records whose keys are unique resolve to themselves, with no warning")
    func uniqueRecordsUntouched() {
        let drafts = [
            RecordDraft(file: 0, declaration: 1, isFileScoped: true, hash: 3, sharesLine: false, children: [
                RecordDraft(declaration: 0, hash: 0, sharesLine: false, children: []),
                RecordDraft(declaration: 1, hash: 1, sharesLine: true, children: [])
            ]),
            RecordDraft(file: 1, declaration: 2, isFileScoped: false, hash: 0, sharesLine: false, children: [])
        ]
        let input = RecordCase(drafts: drafts)
        let resolved = KeyCollisions.resolve(input.records)
        let forms = resolved.records.map { KeyForm.withoutFile($0.key, file: $0.file) }
        let again = KeyCollisions.resolve(resolved.records)

        #expect(Self.checkCollisions(input, resolved: resolved, forms: forms, again: again))
        #expect(resolved.records == input.records)
        #expect(resolved.warnings.isEmpty)
    }

    @Test("planted defects' resolutions fail P4.7's law")
    func collisionDefectsDetected() {
        let input = RecordCase(drafts: Self.siblingDrafts)
        let resolved = KeyCollisions.resolve(input.records)
        let forms = resolved.records.map { KeyForm.withoutFile($0.key, file: $0.file) }
        let again = KeyCollisions.resolve(resolved.records)
        let stale = resolved.records.indices.map { index in
            let record = resolved.records[index]
            return record.replacingKeys(key: record.key, parentKey: input.records[index].parentKey)
        }
        let oldForms = resolved.records.map { Self.formBeforeB11($0.key, file: $0.file) }
        var keeping = resolved.records
        keeping[1] = input.records[1]
        let renamedWarnings = Self.warningsNamingNewKeys(
            of: input,
            shared: RecordGen.sharedKeys(of: input.records),
            resolved: resolved.records
        )

        #expect(Self.checkCollisions(input, resolved: resolved, forms: forms, again: again))
        PlantedDefect.expectDetected("parent keys not followed", sourceLocation: #_sourceLocation) {
            Self.checkCollisions(input, resolved: (stale, resolved.warnings), forms: forms, again: (stale, []))
        }
        PlantedDefect.expectDetected("B11's matching form before its fix", sourceLocation: #_sourceLocation) {
            Self.checkCollisions(input, resolved: resolved, forms: oldForms, again: again)
        }
        PlantedDefect.expectDetected("a member of a shared key keeping its key", sourceLocation: #_sourceLocation) {
            Self.checkCollisions(input, resolved: (keeping, resolved.warnings), forms: forms, again: (keeping, []))
        }
        PlantedDefect.expectDetected("warnings naming a member's new key", sourceLocation: #_sourceLocation) {
            Self.checkCollisions(input, resolved: (resolved.records, renamedWarnings), forms: forms, again: again)
        }
    }
}

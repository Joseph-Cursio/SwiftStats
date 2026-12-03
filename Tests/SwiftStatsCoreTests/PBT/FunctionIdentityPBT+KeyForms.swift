//
//  FunctionIdentityPBT+KeyForms.swift
//  SwiftStatsCoreTests
//
//  The key form property: `KeyForm`'s reading of a key's file parts
//  (PRD §6.6 rule 2, B11, decided 2026-12-01) on keys drafted by their
//  parts (`KeyFormGen`), not on records: whether a key names its file,
//  the matching form without it, and the form with another file's part
//  in its place, each from the draft. Its check, its classes, the
//  property, its examples (a decoy with a location and no part naming the
//  file, a segment naming the file twice, a part naming the file in a
//  nested segment), and a meta-test feeding planted defects' output to
//  the check. It parses nothing.
//

import PropertyBased
@testable import SwiftStatsCore
import Testing

/// The key form property: file parts read by the whole file name.
extension FunctionIdentityPBT {
    /// The key form property's base runs, over the engine's 100: a draw
    /// and three reads cost microseconds. The rarest class, a segment
    /// naming the file twice, came in 91 of `KeyFormGenTests`' 1,000 draws;
    /// design D14: `(1 - 0.091)^300`, about 4 * 10^-13, is the chance a run
    /// misses it.
    static let keyFormRuns = 300
    /// What the tally counts for a key naming its file.
    static let ownPart = "a part naming the file"
    /// What it counts for a key naming no file under test.
    static let noOwnPart = "no part naming the file"
    /// What it counts for a part naming a decoy file.
    static let decoyPart = "a decoy part"
    /// What it counts for a location after a decoy part.
    static let decoyLocation = "a location after a decoy"
    /// What it counts for a part naming the file in a nested segment.
    static let nestedOwnPart = "a part naming the file in a nested segment"
    /// What it counts for a segment naming the file twice.
    static let fileTwice = "a segment naming the file twice"
    /// The classes the property must reach.
    static let keyFormAntecedents = [ownPart, noOwnPart, decoyPart, decoyLocation, nestedOwnPart, fileTwice]

    /// The classes `draft` falls in.
    static func keyFormLabels(of draft: KeyFormDraft) -> [String] {
        let parts = draft.segments.map(\.parts)
        let isOwn = { (part: KeyFormDraft.Parts) in part == .own || part == .twice }
        return [
            (draft.hasOwnPart, ownPart),
            (draft.hasOwnPart == false, noOwnPart),
            (parts.contains(.decoy), decoyPart),
            (draft.segments.contains { $0.parts == .decoy && $0.location.isEmpty == false }, decoyLocation),
            (parts.dropFirst().contains(where: isOwn), nestedOwnPart),
            (parts.contains(.twice), fileTwice)
        ]
        .filter(\.0)
        .map(\.1)
    }

    /// Whether `hasFile`, `KeyForm.hasFileSegment`, `without`,
    /// `KeyForm.withoutFile`, and `replaced`, `KeyForm.replacingFileSegments`
    /// with `KeyFormDraft.replacement`, of `draft`'s key and file, are what
    /// the draft gives: a file part only when one names the whole file,
    /// and each form with every such part gone (or replaced) with the
    /// location after it, and, from the first such part on, each later
    /// segment's ending location gone. Records an issue for each that
    /// fails.
    static func checkKeyForms(_ draft: KeyFormDraft, hasFile: Bool, without: String, replaced: String) -> Bool {
        let expectedWithout = draft.expected(replacement: "")
        let expectedReplaced = draft.expected(replacement: KeyFormDraft.replacement)
        return holds(
            [
                (hasFile == draft.hasOwnPart, "reads the key as \(hasFile ? "naming" : "not naming") its file"),
                (
                    without == expectedWithout,
                    "gives the matching form \(without.debugDescription), not \(expectedWithout.debugDescription)"
                ),
                (
                    replaced == expectedReplaced,
                    "replaces the file parts as \(replaced.debugDescription), not \(expectedReplaced.debugDescription)"
                )
            ],
            subject: "reading \(draft.testDescription)"
        )
    }

    /// Whether `KeyForm` reads `draft` by its parts, through
    /// `checkKeyForms`.
    static func checkKeyForms(_ draft: KeyFormDraft) -> Bool {
        checkKeyForms(
            draft,
            hasFile: KeyForm.hasFileSegment(draft.key, file: KeyFormDraft.file),
            without: KeyForm.withoutFile(draft.key, file: KeyFormDraft.file),
            replaced: KeyForm.replacingFileSegments(
                in: draft.key,
                file: KeyFormDraft.file,
                with: KeyFormDraft.replacement
            )
        )
    }

    /// A segment of `declaration` with `parts` and `location`, no number
    /// and no second location.
    static func formSegment(
        _ declaration: String,
        _ parts: KeyFormDraft.Parts,
        _ location: [Int]
    ) -> KeyFormDraft.Segment {
        KeyFormDraft.Segment(
            declaration: declaration,
            ordinal: nil,
            parts: parts,
            location: location,
            secondLocation: []
        )
    }

    // MARK: Key forms

    /// Invariant: a key names its file exactly when a part ` @ <file>`
    /// names the whole file; its matching form drops each such part with
    /// the location after it and, from the first such part on, the
    /// location ending each later segment; replacing the parts writes the
    /// replacement in each one's place by the same rule; a part naming a
    /// file whose name extends the file's, before any part naming it,
    /// keeps its location.
    /// Why it holds: `KeyForm`'s header and doc comments (PRD §6.1 and
    /// §6.6 rule 2; B11, the location `KeyCollisions` appends to a key
    /// nested under a file-scoped one; decided 2026-12-01, a file part
    /// counts only when the end of the key, a `:` or ` / ` follows it).
    /// Why it might not: the keys are drafted, not collected, so they hold
    /// shapes no scan writes (a part naming the file in a nested segment,
    /// twice in one segment); a part naming the file is never followed by
    /// a number ` #k` (a sibling's number comes before it), and the first
    /// of two in one segment has a location after it (forced: else neither
    /// names the whole file). Declarations come from short pools that hold
    /// no ` @ `, ` / ` or `:digits` (assumed).
    /// Oracle: the generating model; planted defects: B11's form before its
    /// fix, `hasFileSegment` as `contains` and `withoutFile` taking the
    /// first marker (the rules before the decision), and the end-location
    /// rule applied from the start, each detected.
    /// Tier: Strict (stop-ship).
    @Test(
        "a key's file parts are read by the whole file name, its forms drop or replace them and the locations they own",
        .timeLimit(PBTBudget.timeLimit)
    )
    func keyFormsFollowTheFileParts() async {
        let latch = FirstFailureLatch()
        let tally = AntecedentTally()
        await propertyCheck(count: PBTBudget.runs(Self.keyFormRuns), input: KeyFormGen.keys) { draft in
            PBTTrace.note(draft)
            Self.keyFormLabels(of: draft).forEach(tally.fire)
            let file = KeyFormDraft.file
            let hasFile = KeyForm.hasFileSegment(draft.key, file: file)
            let without = KeyForm.withoutFile(draft.key, file: file)
            let replaced = KeyForm.replacingFileSegments(in: draft.key, file: file, with: KeyFormDraft.replacement)
            if Self.checkKeyForms(draft, hasFile: hasFile, without: without, replaced: replaced) == false {
                PBTTrace.firstFailure(draft, latch: latch)
            }
        }
        tally.report()
        tally.requireFired(Self.keyFormAntecedents, unlessFailed: latch, sourceLocation: #_sourceLocation)
    }

    @Test("a decoy part's location stays when no part names the file: Lib::func f() @ Fx12:3 is its own form")
    func decoyLocationKept() {
        let draft = KeyFormDraft(segments: [Self.formSegment("Lib::func f()", .decoy, [3])])

        #expect(Self.checkKeyForms(draft))
        #expect(KeyForm.withoutFile(draft.key, file: KeyFormDraft.file) == "Lib::func f() @ Fx12:3")
    }

    @Test("a segment naming the file twice loses both parts: Lib::f() @ F:2 @ F / g() reads Lib::f() / g()")
    func fileNamedTwice() {
        let draft = KeyFormDraft(segments: [
            KeyFormDraft.Segment(
                declaration: "Lib::f()",
                ordinal: nil,
                parts: .twice,
                location: [2],
                secondLocation: []
            ),
            Self.formSegment("g()", .noFile, [])
        ])

        #expect(Self.checkKeyForms(draft))
        #expect(KeyForm.withoutFile(draft.key, file: KeyFormDraft.file) == "Lib::f() / g()")
    }

    @Test("a part naming the file in a nested segment drops the locations ending the segments after it")
    func nestedPartDropsLaterLocations() {
        let draft = KeyFormDraft(segments: [
            Self.formSegment("Lib::func f()", .noFile, [4]),
            Self.formSegment("func g()", .own, [5, 6]),
            Self.formSegment("func h(_: Int) -> Int", .decoy, [7])
        ])

        #expect(Self.checkKeyForms(draft))
        #expect(KeyForm.withoutFile(draft.key, file: KeyFormDraft.file)
            == "Lib::func f():4 / func g() / func h(_: Int) -> Int @ Fx12")
    }

    @Test("planted defects' readings fail the key form property's law")
    func keyFormDefectsDetected() {
        let decoy = KeyFormDraft(segments: [Self.formSegment("Lib::func f()", .decoy, [3])])
        let nested = KeyFormDraft(segments: [
            Self.formSegment("Lib::func f()", .own, [1]),
            Self.formSegment("func g()", .noFile, [2, 3])
        ])
        let file = KeyFormDraft.file

        #expect(Self.checkKeyForms(decoy) && Self.checkKeyForms(nested))
        PlantedDefect.expectDetected("hasFileSegment as contains", sourceLocation: #_sourceLocation) {
            Self.checkKeyForms(
                decoy,
                hasFile: decoy.key.contains(KeyFormDraft.fileMarker + file),
                without: decoy.key,
                replaced: decoy.key
            )
        }
        PlantedDefect.expectDetected("the end-location rule applied from the start", sourceLocation: #_sourceLocation) {
            Self.checkKeyForms(decoy, hasFile: false, without: "Lib::func f() @ Fx12", replaced: decoy.key)
        }
        PlantedDefect.expectDetected("B11's form before its fix", sourceLocation: #_sourceLocation) {
            Self.checkKeyForms(
                nested,
                hasFile: true,
                without: Self.formBeforeB11(nested.key, file: file),
                replaced: KeyForm.replacingFileSegments(in: nested.key, file: file, with: KeyFormDraft.replacement)
            )
        }
        PlantedDefect.expectDetected("withoutFile taking the first marker", sourceLocation: #_sourceLocation) {
            Self.checkKeyForms(
                decoy,
                hasFile: false,
                without: "Lib::func f()x12:3",
                replaced: decoy.key
            )
        }
    }
}

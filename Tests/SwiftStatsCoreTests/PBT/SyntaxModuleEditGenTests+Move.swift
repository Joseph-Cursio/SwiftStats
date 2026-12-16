//
//  SyntaxModuleEditGenTests+Move.swift
//  SwiftStatsCoreTests
//
//  The drafted package edit generator's census and meta-test of the move
//  (design-v2 §4.2, the R2.7 card): from the fixed seed, a thousand moves
//  reach each class `SyntaxModuleEditGen+Move` names, refusals and their
//  reasons among them, an exact number of times; and every move renders
//  files that parse with no error, under today's names, the draft changed
//  in one held top-level slot's file only (or, refused, not at all), its
//  target's other files and every other target's files byte for byte as
//  before, its target's lines the same lines, and, read from the text,
//  exactly that slot's declaration and those textually inside it gone from
//  one file to another; the moved slot is not `private`, not declared again
//  under `#if TWIN`, and its family neither names nor is named by a
//  `private` family; and each class is counted exactly when the text shows
//  it (`+MoveText`).
//

import PropertyBased
import SwiftParser
@testable import SwiftStatsCore
import Testing

extension SyntaxModuleEditGenTests {
    /// What is wrong with `edit`'s move as a whole: names not today's;
    /// not exactly one of "a move kept" and a refusal; anything but slots
    /// edited; a refusal that changes the draft; a move kept that changes
    /// more than one slot's file, or a nested slot's, or keeps it in its
    /// file, or whose text is not as `movedTextFindings(_:place:)` wants.
    static func moveFindings(_ edit: SyntaxModuleEdit) -> [String] {
        var findings: [String] = []
        let standard = SyntaxModuleNames.standard
        for names in [edit.before, edit.names] {
            let today = names.targets == standard.targets && names.c99Names == standard.c99Names
            if today == false || names.slots.isEmpty == false {
                findings.append("names \(names.targets) \(names.slots)")
            }
        }
        let kept = edit.labels.contains(SyntaxModuleEditGen.moveKept)
        let refusals = edit.labels.filter { $0.hasPrefix(SyntaxModuleEditGen.moveRefused) }
        if (kept ? 0 : 1) != refusals.count {
            findings.append("kept \(kept), refusals \(refusals)")
        }
        if edit.edited.with(slots: edit.draft.slots).testDescription != edit.draft.testDescription {
            findings.append("more than slots edited")
        }
        guard kept else {
            let same = edit.edited.testDescription == edit.draft.testDescription
            return findings + (same ? [] : ["a refused move changes the draft"])
        }
        guard let place = movedPlace(edit), let type = edit.draft.resolved[place], type.parent == nil,
              edit.edited.resolved[place]?.file != type.file else {
            return findings + ["no one top-level slot moved"]
        }
        return findings + movedTextFindings(edit, place: place)
    }

    /// What is wrong with the text of `edit`, which moves the top-level
    /// slot at `place`: another target's files or another file of its
    /// target changed; its target's lines not the same lines; declarations,
    /// read from the text, moved other than the moved slot's and those
    /// textually inside it, each from its old file to its new.
    static func movedTextFindings(_ edit: SyntaxModuleEdit, place: Int) -> [String] {
        var findings: [String] = []
        let held = edit.draft.resolved
        let from = held[place]?.file ?? 0
        let into = edit.edited.resolved[place]?.file ?? 0
        let target = SyntaxModuleDraft.targetNames[SyntaxModuleDraft.target(of: place)]
        let (before, after) = (edit.draft.files, edit.edited.files)
        for (name, texts) in before where name != target && texts.map(\.source) != (after[name] ?? []).map(\.source) {
            findings.append("target \(name) changed")
        }
        let old = before[target] ?? []
        let new = after[target] ?? []
        for file in old.indices where file != from && file != into && old[file].source != new[file].source {
            findings.append("file \(file) changed")
        }
        let lines = { (texts: [(name: String, source: String)]) in
            texts.flatMap { $0.source.split(separator: "\n") }.sorted()
        }
        if lines(old) != lines(new) {
            findings.append("lines differ")
        }
        let inside = { (slot: Int) in
            sequence(first: slot) { held[$0].flatMap { $0.inExtension ? nil : $0.parent } }.contains(place)
        }
        let goes = Set(held.values.filter { inside($0.place) }.map(\.name))
        let (was, now) = (declaredFiles(old), declaredFiles(new))
        for name in Set(was.keys).union(now.keys) {
            let expected = goes.contains(name) ? [into] : was[name]
            if now[name] != expected || goes.contains(name) && was[name] != [from] {
                findings.append("\(name) declared in \(was[name] ?? []), then \(now[name] ?? [])")
            }
        }
        return findings
    }

    @Test("a thousand moves reach each move, refusal and moved-block class exactly so often")
    func moves() throws {
        var random = Self.seeded
        var counts: [String: Int] = [:]
        for _ in 0..<Self.draws {
            let edit = try SyntaxModuleEditGen.moved.run(using: &random, limit: Self.attempts)
            for label in edit.labels {
                counts[label, default: 0] += 1
            }
        }

        #expect(counts == Self.moveCensus)
    }

    @Test("every move parses, moves one top-level block and what it holds, passes its vetting and its classes")
    func movesRenderAsDrawn() throws {
        var random = Self.seeded
        for _ in 0..<Self.draws {
            let edit = try SyntaxModuleEditGen.moved.run(using: &random, limit: Self.attempts)
            var parsed = true
            for texts in edit.edited.files.values {
                parsed = parsed && texts.allSatisfy { Parser.parse(source: $0.source).hasError == false }
            }
            let found = Self.moveFindings(edit)
            let vetting = Self.moveVettingFindings(edit)
            let classes = Self.moveLabelFindings(edit)

            #expect(parsed, "\(edit.testDescription)")
            #expect(found.isEmpty, "\(found)\n\(edit.testDescription)")
            #expect(vetting.isEmpty, "\(vetting)\n\(edit.testDescription)")
            #expect(classes.isEmpty, "\(classes)\n\(edit.testDescription)")
        }
    }
}

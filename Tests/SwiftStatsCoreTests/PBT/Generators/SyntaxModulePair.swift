//
//  SyntaxModulePair.swift
//  SwiftStatsCoreTests
//
//  Two drafted packages for `TypeDiffPBT` (M7b, design §9.4): a draft and
//  the same draft after a few edits, so most of their types pair by
//  identity and some are added, removed or changed: a slot held or
//  dropped (dropping a parent moves its nested slots to the top level, so
//  their identities change too), a slot's kind changed, a reference added.
//  The labels compare the two drafts' held slots by target and path.
//

import Testing

/// A draft and an edited copy of it.
struct SyntaxModulePair: Sendable, CustomTestStringConvertible {
    /// What an edit does.
    enum Action: String, CaseIterable, Sendable {
        /// Adds `reference`.
        case addReference
        /// Gives the slot at `place` the kind `kind`.
        case changeKind
        /// Holds the slot at `place` if dropped, else drops it.
        case togglePresence
    }

    /// One edit.
    struct Edit: Sendable {
        /// What it does.
        let action: Action
        /// The slot it changes.
        let place: Int
        /// The kind it gives.
        let kind: SyntaxModuleDraft.Kind
        /// The reference it adds.
        let reference: SyntaxModuleDraft.Reference
    }

    /// What the census and `TypeDiffPBT` count when a type is held only in
    /// the second draft.
    static let added = "a type added"
    /// When a type is held only in the first draft.
    static let removed = "a type removed"
    /// When a type held in both changes kind.
    static let kindChanged = "a kind changed"
    /// When the second draft keeps a reference the first doesn't.
    static let referenceAdded = "a reference added"

    /// The first draft.
    let first: SyntaxModuleDraft
    /// The edits that make the second.
    let edits: [Edit]

    /// The second draft.
    var second: SyntaxModuleDraft {
        var changed = first.slots
        var newReferences: [SyntaxModuleDraft.Reference] = []
        for edit in edits {
            let slot = changed[edit.place]
            switch edit.action {
            case .addReference:
                newReferences.append(edit.reference)

            case .changeKind:
                changed[edit.place] = SyntaxModuleDraft.Slot(
                    present: slot.present,
                    kind: edit.kind,
                    file: slot.file,
                    parent: slot.parent,
                    inExtension: slot.inExtension,
                    fileScoped: slot.fileScoped
                )

            case .togglePresence:
                changed[edit.place] = SyntaxModuleDraft.Slot(
                    present: slot.present == false,
                    kind: slot.kind,
                    file: slot.file,
                    parent: slot.parent,
                    inExtension: slot.inExtension,
                    fileScoped: slot.fileScoped
                )
            }
        }
        return first.with(slots: changed).adding(newReferences)
    }

    /// Both drafts' files, readable.
    var testDescription: String {
        "first:\n\(first.testDescription)\nsecond:\n\(second.testDescription)"
    }

    /// The classes the pair falls in, each once.
    var labels: [String] {
        let edited = second
        let kinds = { (draft: SyntaxModuleDraft) in
            Dictionary(draft.resolved.values.map { ("\($0.target) \($0.path)", $0.kind) }) { lhs, _ in lhs }
        }
        let before = kinds(first)
        let after = kinds(edited)
        let referenceText = { (draft: SyntaxModuleDraft) in
            Set(draft.keptReferences.map { "\($0.reference.source) \($0.reference.target) \($0.reference.form)" })
        }
        let checks = [
            (after.keys.contains { before[$0] == nil }, Self.added),
            (before.keys.contains { after[$0] == nil }, Self.removed),
            (after.contains { key, kind in before[key].map { $0 != kind } ?? false }, Self.kindChanged),
            (referenceText(edited).subtracting(referenceText(first)).isEmpty == false, Self.referenceAdded)
        ]
        return checks.filter(\.0).map(\.1)
    }
}

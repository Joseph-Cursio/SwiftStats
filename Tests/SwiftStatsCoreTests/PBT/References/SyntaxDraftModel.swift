//
//  SyntaxDraftModel.swift
//  SwiftStatsCoreTests
//
//  The syntax types a drafted package should store (M7b PBT round 2,
//  R2.1 `storedTypesAreTheDraftsTypes`), written from the words of the
//  SwiftCodeMetrics Spec §2.2 (types, keys, local types, extension
//  merging, extension groups, nesting families), §2.5 (test modules) and
//  §7.3 (the resolved extended type), and of the M7b design §1.2 (target
//  names out), §1.3 (the walk's file order), §2.3 (`kind`, `isTest`,
//  `file`, `line`), §3.2 (expected path, the primary record as amended
//  2026-12-11), §3.3 (groups and their place), §3.4 (local types),
//  §3.5 and §3.6 (the identity key), over the draft's own decisions
//  (`SyntaxModuleDraft`, `+Text`) and the lines its rendering reports
//  (`SyntaxModuleRendering+Lines`). Written apart from the product's join
//  and identity code, which its author did not read. Its values and orders
//  are in `+Types`; the orders are derived there from the design's words,
//  sharing only the repository's normaliser `NFC.normalized`.
//
//  - A held slot is a nominal type of its target (by target name, §1.2),
//    its path the draft's dotted path (§3.2's expected path: an extension
//    of its parent adds nothing), its `typeFile` its file's path when its
//    nesting family's top-level type is `private` (R2.1's card), else ''.
//    A slot and its `#if TWIN` declarations are one type (Spec §2.2's key,
//    §3.2's variants); kind, file and line are its first declaration's in
//    the walk's order: file by NFC bytes, code point order breaking ties,
//    then line (§1.3, §3.2 as ruled). Each declaration is on its own
//    line, so the column never decides.
//  - A placed local type is a struct, its path its own name (Spec §2.2:
//    keyed by its function's key plus its name; §3.5: locals of one name in
//    two functions share the three-part key), its `localTo` its enclosing
//    function. The text of SwiftStats' key for that function is
//    *unspecified* by these sections (§3.4 says only that it is the
//    function record's key), so the model names the function by where the
//    draft put it, and a property compares how locals are partitioned by
//    it. Its `typeFile` is '', inside a `private` family too: the Spec adds
//    a file "only when the type is `private` or `fileprivate`" (§2.2, Key),
//    a local type is file-scoped only when it is itself declared so (the
//    owner's ruling of 2026-12-11; design §3.6), and a draft never declares
//    a local `private`.
//  - A struct nested in a group's extension is a nominal struct whose path
//    is the group's, then its own name (§3.2, J2).
//  - An extension group is one type per (target, extended type as written):
//    a drawn group's `Array`, `String` or `Double`, and any extension of a
//    slot of a `private` family from another file. Spec §2.2's group rule
//    doesn't say this in words (a `private` type has a module
//    declaration). It rests on Spec §2.2's key rule (the file is added for
//    a `private` type, so a lookup from another file finds no key), on
//    design §3.3 (the extensions of "any other type" form one group per
//    module and resolved extended path), and on SwiftCodeMetrics'
//    behaviour seen at bring-up (`SyntaxModuleDraft+Labels`: it resolves a
//    `private` type only in its file; the r2p1-07 bring-up saw such a head
//    read as a group placed there): on this clause the model is not
//    independent of SwiftCodeMetrics. Kind `extension_group`,
//    `typeFile` '', no `localTo`, placed at its first fact's head in (file
//    in code point order, line) (§2.3, §3.3).
//  - A type of a test target is `isTest` (§2.3, Spec §2.5).
//

@testable import SwiftStatsCore

/// The syntax types a drafted package should store.
enum SyntaxDraftModel {
    /// One extension declaration of a group: what it extends, and its head.
    private struct GroupFact {
        /// The extended type as written.
        let extended: String
        /// Its head's line.
        let line: SyntaxModuleRendering.Line
    }

    /// A group: its target and extended type.
    private struct GroupKey: Hashable {
        /// The target's place.
        let target: Int
        /// The extended type as written.
        let extended: String
    }

    /// The kind a group is stored with (§2.3).
    static let groupKind = "extension_group"
    /// The kind a local type and a group's nested struct are declared with.
    static let structKind = SyntaxModuleDraft.Kind.structType.rawValue

    /// Every syntax type `draft` should store, in `StoredType.precedes`
    /// order.
    static func types(of draft: SyntaxModuleDraft) -> [StoredType] {
        let held = draft.resolved
        let lines = draft.lines
        let found = held.values.compactMap { slotType($0, draft: draft, held: held, lines: lines) }
            + localTypes(draft, held: held, lines: lines)
            + groupStructs(draft, lines: lines)
            + groups(draft, held: held, lines: lines)
        return found.sorted(by: StoredType.precedes)
    }

    /// The held slot `type` as a stored type: merged with its placed twins,
    /// kind and place from the first declaration in the walk's order.
    private static func slotType(
        _ type: SyntaxModuleDraft.Resolved,
        draft: SyntaxModuleDraft,
        held: [Int: SyntaxModuleDraft.Resolved],
        lines: [SyntaxModuleRendering.Mark: SyntaxModuleRendering.Line]
    ) -> StoredType? {
        guard let own = lines[.slot(type.place)] else {
            return nil
        }
        let twins = draft.twins.indices.compactMap { index -> (line: SyntaxModuleRendering.Line, kind: String)? in
            let twin = draft.twins[index]
            guard twin.place == type.place, let line = lines[.twin(index)] else {
                return nil
            }
            return (line, draft.twinDeclaration(twin, of: type).kind.rawValue)
        }
        let declarations = [(line: own, kind: type.kind.rawValue)] + twins
        let first = declarations.min { lhs, rhs in
            walkPrecedes(
                (draft.path(of: lhs.line), lhs.line.line), (draft.path(of: rhs.line), rhs.line.line)
            )
        } ?? (own, type.kind.rawValue)
        return StoredType(
            module: SyntaxModuleDraft.targetNames[type.target],
            typePath: type.path,
            typeFile: .specified(familyFile(of: type, draft: draft, held: held, lines: lines) ?? ""),
            kindClass: .nominal,
            localTo: nil,
            kind: first.kind,
            isTest: draft.isTest(type.target),
            file: draft.path(of: first.line),
            line: first.line.line
        )
    }

    /// The path of the file declaring `type`'s family's top-level slot,
    /// when that slot is `private`; nil otherwise.
    private static func familyFile(
        of type: SyntaxModuleDraft.Resolved,
        draft: SyntaxModuleDraft,
        held: [Int: SyntaxModuleDraft.Resolved],
        lines: [SyntaxModuleRendering.Mark: SyntaxModuleRendering.Line]
    ) -> String? {
        guard held[type.root]?.fileScoped == true, let line = lines[.slot(type.root)] else {
            return nil
        }
        return draft.path(of: line)
    }

    /// The placed local types: each a struct in its own function.
    private static func localTypes(
        _ draft: SyntaxModuleDraft,
        held: [Int: SyntaxModuleDraft.Resolved],
        lines: [SyntaxModuleRendering.Mark: SyntaxModuleRendering.Line]
    ) -> [StoredType] {
        draft.placedLocals.enumerated().compactMap { index, local in
            guard let line = lines[.local(index)] else {
                return nil
            }
            // '' in a `private` family too: Spec §2.2's Key adds the file
            // only for a type declared `private` or `fileprivate`, and the
            // draft declares every local plainly (ruled 2026-12-11, §3.6).
            return StoredType(
                module: SyntaxModuleDraft.targetNames[line.target],
                typePath: "Local\(local.name)",
                typeFile: .specified(""),
                kindClass: .nominal,
                localTo: enclosing(of: local, index: index, target: line.target, held: held),
                kind: structKind,
                isTest: draft.isTest(line.target),
                file: draft.path(of: line),
                line: line.line
            )
        }
    }

    /// The slot whose method holds the placed `local`: its host when held
    /// and no protocol; nil when it sits in a free function.
    static func host(
        of local: SyntaxModuleDraft.Local,
        held: [Int: SyntaxModuleDraft.Resolved]
    ) -> SyntaxModuleDraft.Resolved? {
        held[local.host].flatMap { $0.kind == .protocolType ? nil : $0 }
    }

    /// The function the placed local numbered `index` is declared in, in
    /// the target at `target`: its `localTo` (§3.4), named by where the
    /// draft put it.
    static func enclosing(
        of local: SyntaxModuleDraft.Local,
        index: Int,
        target: Int,
        held: [Int: SyntaxModuleDraft.Resolved]
    ) -> Enclosing {
        Enclosing(
            module: SyntaxModuleDraft.targetNames[target],
            host: host(of: local, held: held)?.path,
            function: "local\(index)"
        )
    }

    /// The structs placed groups declare nested in their extended type.
    private static func groupStructs(
        _ draft: SyntaxModuleDraft,
        lines: [SyntaxModuleRendering.Mark: SyntaxModuleRendering.Line]
    ) -> [StoredType] {
        draft.groups.enumerated().compactMap { index, group in
            guard let line = lines[.groupInner(index)] else {
                return nil
            }
            return StoredType(
                module: SyntaxModuleDraft.targetNames[line.target],
                typePath: "\(group.extendedType).Inner\(index)",
                typeFile: .specified(""),
                kindClass: .nominal,
                localTo: nil,
                kind: structKind,
                isTest: draft.isTest(line.target),
                file: draft.path(of: line),
                line: line.line
            )
        }
    }

    /// The extension groups: one per target and extended type, at its
    /// first fact.
    private static func groups(
        _ draft: SyntaxModuleDraft,
        held: [Int: SyntaxModuleDraft.Resolved],
        lines: [SyntaxModuleRendering.Mark: SyntaxModuleRendering.Line]
    ) -> [StoredType] {
        var facts: [GroupFact] = draft.groups.indices.compactMap { index in
            lines[.group(index)].map { GroupFact(extended: draft.groups[index].extendedType, line: $0) }
        }
        // The rendering puts every head in its extended slot's target
        // (`SyntaxModuleRendering`: `placeBody`, the conformance and
        // extension-member forms and a parent's extension all add to the
        // slot's own target), so the files compared here are one target's.
        // A head in another target would need design §3.3's rule for a
        // type "declared in another package module": a group, `private` or
        // not.
        for (mark, line) in lines {
            guard case let .head(inner) = mark,
                  let extended = extendedSlot(of: inner, draft: draft, held: held).flatMap({ held[$0] }),
                  let root = held[extended.root], root.fileScoped, root.file != line.file else {
                continue
            }
            facts.append(GroupFact(extended: extended.path, line: line))
        }
        let keyed = Dictionary(grouping: facts) { GroupKey(target: $0.line.target, extended: $0.extended) }
        return keyed.compactMap { key, members in
            let first = members.min { lhs, rhs in
                factPrecedes(
                    (draft.path(of: lhs.line), lhs.line.line), (draft.path(of: rhs.line), rhs.line.line)
                )
            }
            return first.map { fact in
                StoredType(
                    module: SyntaxModuleDraft.targetNames[key.target],
                    typePath: key.extended,
                    typeFile: .specified(""),
                    kindClass: .extensionGroup,
                    localTo: nil,
                    kind: groupKind,
                    isTest: draft.isTest(key.target),
                    file: draft.path(of: fact.line),
                    line: fact.line.line
                )
            }
        }
    }

    /// The slot an extension block's head extends, by the mark the block
    /// holds: a slot's parent, a reference's source (a conformance, an
    /// extension member, a protocol's method), the `Shadow` user's slot.
    static func extendedSlot(
        of inner: SyntaxModuleRendering.Mark,
        draft: SyntaxModuleDraft,
        held: [Int: SyntaxModuleDraft.Resolved]
    ) -> Int? {
        switch inner {
        case let .slot(place):
            held[place]?.parent
        case let .reference(index):
            draft.references.indices.contains(index) ? draft.references[index].source : nil
        case .shadowUse:
            draft.shadowUser
        case .aliased, .group, .groupInner, .groupMember, .head, .local, .localMember, .twin:
            nil
        }
    }
}

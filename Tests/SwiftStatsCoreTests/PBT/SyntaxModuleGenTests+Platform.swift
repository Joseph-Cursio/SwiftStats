//
//  SyntaxModuleGenTests+Platform.swift
//  SwiftStatsCoreTests
//
//  The drafted package generator's meta-tests' check on a slot named like
//  a platform type (M7b, design §9.4, `SyntaxModuleDraft.Shadow`): the
//  slot is declared as `Bool` and its use spelled `Swift.Bool` once, in
//  its target, worked out here from the decisions; and the example pinning
//  the text and the label on hand-built drafts.
//

@testable import SwiftStatsCore
import Testing

extension SyntaxModuleGenTests {
    /// Whether `draft`'s files, given the held-slot declarations counted
    /// from them (`declared`, keyed `"<target> <name>"`), hold its
    /// `Shadow` as drawn: when it is drawn in a held target, its slot, if
    /// held, is declared once as `Bool` and never by its own name, and
    /// `Swift.Bool` is spelled once in that target's files when the use's
    /// slot (the offset `place + 1 + source % 4`, wrapped) is held; else
    /// neither is anywhere. Worked out from the decisions here, not read
    /// from the interpreter's `shadowedPlace` or `shadowUser`.
    static func shadowHolds(
        _ draft: SyntaxModuleDraft,
        files: [String: [(name: String, source: String)]],
        declared: [String: Int]
    ) -> Bool {
        let shadow = draft.shadow
        let width = SyntaxModuleDraft.slotsPerTarget
        let drawn = shadow.present && shadow.module < draft.targetCount
        let offset = shadow.place % width
        let named = shadow.module * width + offset
        let user = shadow.module * width + (offset + 1 + shadow.source % (width - 1)) % width
        let target = SyntaxModuleDraft.targetNames[shadow.module]
        let uses = files.compactMapValues { texts in
            let count = texts.map { $0.source.components(separatedBy: "Swift.Bool").count - 1 }.reduce(0, +)
            return count > 0 ? count : nil
        }
        let renamed = drawn && draft.slots[named].present
        let bools = declared.filter { $0.key.hasSuffix(" Bool") }
        let ownName = "\(target) \(SyntaxModuleDraft.prefixes[shadow.module])\(offset)"
        return uses == (drawn && draft.slots[user].present ? [target: 1] : [:])
            && bools == (renamed ? ["\(target) Bool": 1] : [:])
            && (renamed == false || declared[ownName] == nil)
    }

    /// A held slot of `kind` in file `file`, nested in the first slot
    /// when `nested` (else naming the last offset as its parent, which is
    /// never earlier), `private` when `scoped`.
    static func slot(_ kind: SyntaxModuleDraft.Kind, file: Int, nested: Bool, scoped: Bool) -> SyntaxModuleDraft.Slot {
        SyntaxModuleDraft.Slot(
            present: true,
            kind: kind,
            file: file,
            parent: nested ? 0 : SyntaxModuleDraft.slotsPerTarget - 1,
            inExtension: false,
            fileScoped: scoped
        )
    }

    /// A draft of one target, with as many files as its slots use, whose
    /// first slots are `first` (nil when not held) and `second`, and whose
    /// `Shadow`, when `present`, names the first `Bool` and has the second
    /// use it by `form`: nothing else.
    static func shadowDraft(
        _ first: SyntaxModuleDraft.Slot?,
        _ second: SyntaxModuleDraft.Slot,
        form: SyntaxModuleDraft.Form,
        present: Bool
    ) -> SyntaxModuleDraft {
        let absent = SyntaxModuleDraft.Slot(
            present: false, kind: .structType, file: 0, parent: 0, inExtension: false, fileScoped: false
        )
        let fixed = [first ?? absent, second]
        return SyntaxModuleDraft(
            targetCount: 1,
            thirdIsTest: false,
            fileCounts: [max(first?.file ?? 0, second.file) + 1, 1, 1],
            nfdFiles: false,
            slots: fixed + Array(repeating: absent, count: SyntaxModuleGen.poolSize - fixed.count),
            references: [],
            locals: [],
            groups: [],
            imports: Array(repeating: .bare, count: SyntaxModuleGen.fileSlots),
            twins: [],
            shadow: SyntaxModuleDraft.Shadow(present: present, module: 0, place: 0, source: 0, form: form)
        )
    }

    /// A draft of one target whose first slots are `fixed`, with
    /// `references` and `twins`, as many files as its slots use, and a
    /// `Shadow` naming the second slot `Bool` and having the slot
    /// `1 + source` places after it use it, stored.
    static func chainDraft(
        _ fixed: [SyntaxModuleDraft.Slot],
        references: [SyntaxModuleDraft.Reference],
        twins: [SyntaxModuleDraft.Twin],
        source: Int
    ) -> SyntaxModuleDraft {
        let absent = SyntaxModuleDraft.Slot(
            present: false, kind: .structType, file: 0, parent: 0, inExtension: false, fileScoped: false
        )
        return SyntaxModuleDraft(
            targetCount: 1,
            thirdIsTest: false,
            fileCounts: [(fixed.map(\.file).max() ?? 0) + 1, 1, 1],
            nfdFiles: false,
            slots: fixed + Array(repeating: absent, count: SyntaxModuleGen.poolSize - fixed.count),
            references: references,
            locals: [],
            groups: [],
            imports: Array(repeating: .bare, count: SyntaxModuleGen.fileSlots),
            twins: twins,
            shadow: SyntaxModuleDraft.Shadow(present: true, module: 0, place: 1, source: source, form: .stored)
        )
    }

    @Test("a nested Bool is labelled where a superclass chain around the use holds it (Spec §7.3 step 3)")
    func superclassChainIsLabelled() {
        let label = SyntaxModuleDraft.platformSpelled
        let top = Self.slot(.classType, file: 0, nested: false, scoped: false)
        let bool = Self.slot(.classType, file: 0, nested: true, scoped: false)
        let inherit = [SyntaxModuleDraft.Reference(source: 2, target: 0, form: .inherit)]
        let chained = Self.chainDraft([top, bool, top], references: inherit, twins: [], source: 0)
        let expected = "\nclass A0 {\n    class Bool {\n    }\n}\n\nclass A2: A0 {\n    let plat: Swift.Bool\n}\n"
        #expect(chained.files["Alpha"]?.first?.source == expected)
        #expect(chained.labels.contains(label))
        let unlinked = Self.chainDraft([top, bool, top], references: [], twins: [], source: 0)
        #expect(unlinked.labels.contains(label) == false)
        let base = Self.slot(.structType, file: 0, nested: false, scoped: false)
        let structBase = Self.chainDraft([base, bool, top], references: inherit, twins: [], source: 0)
        #expect(structBase.labels.contains(label) == false)
        let inner = SyntaxModuleDraft.Slot(
            present: true, kind: .structType, file: 0, parent: 2, inExtension: false, fileScoped: false
        )
        let around = Self.chainDraft([top, bool, top, inner], references: inherit, twins: [], source: 1)
        let enclosing = "class A2: A0 {\n    struct A3 {\n        let plat"
        #expect(around.files["Alpha"]?.first?.source.contains(enclosing) == true)
        #expect(around.labels.contains(label))
        let later = Self.slot(.classType, file: 1, nested: false, scoped: false)
        let asEnum = [SyntaxModuleDraft.Twin(place: 2, file: 0, kind: .enumType)]
        let unclassed = Self.chainDraft([top, bool, later], references: inherit, twins: asEnum, source: 0)
        #expect(unclassed.files["Alpha"]?.first?.source.hasSuffix("#if TWIN\nenum A2 {\n}\n#endif\n") == true)
        #expect(unclassed.labels.contains(label) == false)
        let laterStruct = Self.slot(.structType, file: 1, nested: false, scoped: false)
        let asClass = [SyntaxModuleDraft.Twin(place: 2, file: 0, kind: .classType)]
        let classed = Self.chainDraft([top, bool, laterStruct], references: inherit, twins: asClass, source: 0)
        #expect(classed.labels.contains(label))
        let structUser = Self.chainDraft([top, bool, base], references: inherit, twins: [], source: 0)
        #expect(structUser.labels.contains(label) == false)
        let conformed = Self.slot(.protocolType, file: 0, nested: false, scoped: false)
        let protocolFirst = [SyntaxModuleDraft.Reference(source: 2, target: 3, form: .inherit)] + inherit
        let second = Self.chainDraft([top, bool, top, conformed], references: protocolFirst, twins: [], source: 0)
        #expect(second.files["Alpha"]?.first?.source.contains("class A2: A3, A0 {") == true)
        #expect(second.labels.contains(label) == false)
        let hidden = Self.slot(.classType, file: 0, nested: false, scoped: true)
        let links = [2, 3].map { SyntaxModuleDraft.Reference(source: $0, target: $0 == 2 ? 3 : 0, form: .inherit) }
        let unseen = Self.chainDraft([hidden, bool, top, later], references: links, twins: [], source: 0)
        #expect(unseen.labels.contains(label) == false)
        let seen = Self.chainDraft([hidden, bool, top, top], references: links, twins: [], source: 0)
        #expect(seen.labels.contains(label))
    }

    @Test("a slot named Bool and another spelling Swift.Bool are labelled only where the plain name reaches the slot")
    func platformNameIsLabelled() {
        let label = SyntaxModuleDraft.platformSpelled
        let type = Self.slot(.structType, file: 0, nested: false, scoped: false)
        let user = Self.slot(.structType, file: 0, nested: false, scoped: false)
        let shadowed = Self.shadowDraft(type, user, form: .stored, present: true)
        let expected = "\nstruct Bool {\n}\n\nstruct A1 {\n    let plat: Swift.Bool\n}\n"
        #expect(shadowed.files["Alpha"]?.first?.source == expected)
        #expect(shadowed.labels.contains(label))
        let signature = Self.shadowDraft(type, user, form: .signature, present: true).files["Alpha"]?.first
        #expect(signature?.source == "\nstruct Bool {\n}\n\nstruct A1 {\n    func plat(_ value: Swift.Bool) {}\n}\n")
        let inside = Self.shadowDraft(type, user, form: .body, present: true).files["Alpha"]?.first
        let method = "    func plat() {\n        let local: Swift.Bool? = nil\n        _ = local\n    }\n"
        #expect(inside?.source == "\nstruct Bool {\n}\n\nstruct A1 {\n" + method + "}\n")
        let scoped = Self.slot(.structType, file: 0, nested: false, scoped: true)
        #expect(Self.shadowDraft(scoped, user, form: .stored, present: true).labels.contains(label))
        let elsewhere = Self.slot(.structType, file: 1, nested: false, scoped: false)
        #expect(Self.shadowDraft(scoped, elsewhere, form: .stored, present: true).labels.contains(label) == false)
        #expect(Self.shadowDraft(type, elsewhere, form: .stored, present: true).labels.contains(label))
        let nested = Self.slot(.structType, file: 0, nested: true, scoped: false)
        let inFamily = Self.shadowDraft(type, nested, form: .stored, present: true)
        #expect(inFamily.files["Alpha"]?.first?.source.contains("struct Bool {\n    struct A1 {") == true)
        #expect(inFamily.labels.contains(label) == false)
        let unheld = Self.shadowDraft(nil, user, form: .stored, present: true)
        #expect(unheld.files["Alpha"]?.first?.source == "\nstruct A1 {\n    let plat: Swift.Bool\n}\n")
        #expect(unheld.labels.contains(label) == false)
        let absent = Self.shadowDraft(type, user, form: .stored, present: false)
        #expect(absent.files["Alpha"]?.first?.source == "\nstruct A0 {\n}\n\nstruct A1 {\n}\n")
        #expect(absent.labels.contains(label) == false)
        let requirement = Self.slot(.protocolType, file: 0, nested: false, scoped: false)
        let required = Self.shadowDraft(type, requirement, form: .signature, present: true).files["Alpha"]?.first
        #expect(required?.source.contains("protocol A1 {\n    func plat(_ value: Swift.Bool)\n}") == true)
        let body = Self.shadowDraft(type, requirement, form: .body, present: true)
        let extended = "extension A1 {\n    func plat() {\n        let local: Swift.Bool? = nil\n"
            + "        _ = local\n    }\n}\n"
        #expect(body.files["Alpha"]?.first?.source.hasSuffix(extended) == true)
        #expect(body.labels.contains(label))
    }
}

//
//  SyntaxDraftModel+Credits.swift
//  SwiftStatsCoreTests
//
//  The references a drafted package places, each as the edge it credits,
//  its kind and where it spells its target (M7b PBT round 2, R2.2; the
//  rules and the sections they come from are in `+Edges`' header). A
//  source is a slot, a local type or a group; a reference in an extension
//  of a slot that its file can't see (a `private` family declared in
//  another file) credits the group that extension forms, as `types(of:)`
//  reads it. A reference's line is the one the rendering reports for the
//  member, clause entry, extension head, body statement, typealias or
//  aliased member that spells its target.
//

/// The model's credits.
extension SyntaxDraftModel {
    /// The raw `EdgeKind` texts a draft can give (M7b design §2.4).
    enum EdgeKindText {
        /// A member's body.
        static let body = "body"
        /// An enum case's payload.
        static let casePayload = "case_payload"
        /// A non-protocol type to a protocol.
        static let conformance = "conformance"
        /// A class to its superclass.
        static let inheritance = "inheritance"
        /// A protocol to a protocol it inherits.
        static let refinement = "refinement"
        /// A member's parameter, return or `throws` type.
        static let signature = "signature"
        /// A stored property's annotation.
        static let storedProperty = "stored_property"
        /// A member typealias's target.
        static let typealiasTarget = "typealias"
    }

    /// One reference a draft places, as the edge it credits.
    struct Credit: Sendable {
        /// The naming type.
        let source: Key
        /// The named type.
        let target: Key
        /// Its edge kind; nil where the cited sections don't decide it.
        let kind: String?
        /// Where it spells its target.
        let place: Place
        /// Whether it surely has a position (§2.4); else it may have none.
        let certain: Bool
    }

    /// A draft, rendered once, read for its credits.
    struct EdgeReading {
        /// The draft.
        let draft: SyntaxModuleDraft
        /// Its held slots.
        let held: [Int: SyntaxModuleDraft.Resolved]
        /// Where its rendering put each mark.
        let lines: [SyntaxModuleRendering.Mark: SyntaxModuleRendering.Line]
        /// Its lines' byte spans.
        let spans: DraftSpans
        /// Each stored type's kind, by key: a slot's merged kind.
        let kinds: [Key: String]
        /// Each source's candidate ranges (§2.4), by their opening lines:
        /// a slot's declaration, its twins and the extensions folded into
        /// it; a local's declaration; a group's extensions.
        let blocks: [Key: [SyntaxModuleRendering.Line]]

        /// `draft` rendered and read.
        init(_ draft: SyntaxModuleDraft) {
            var rendering = SyntaxModuleRendering(draft)
            rendering.place()
            let marked = rendering.lines()
            self.draft = draft
            held = rendering.held
            lines = marked
            spans = DraftSpans(rendering)
            kinds = Dictionary(SyntaxDraftModel.types(of: draft).map { ($0.key, $0.kind) }) { first, _ in first }
            blocks = Self.blocks(draft, held: rendering.held, lines: marked)
        }

        /// The kind an inheritance-clause name gives, in a declaration's
        /// clause (`inherit`) or an extension's (`conformance`), from a
        /// slot of kind `source` naming one of kind `target`: `refinement`
        /// from a protocol to a protocol, `conformance` from any other type
        /// to a protocol, `inheritance` to any other target, whatever the
        /// entry's place in its clause (Spec, "Changes made during the
        /// v0.3 implementation": "Edge kinds", and the third review round's
        /// "a protocol's class constraint ... is an `inheritance` edge").
        static func clauseKind(_ source: SyntaxModuleDraft.Kind, _ target: SyntaxModuleDraft.Kind) -> String {
            guard target == .protocolType else {
                return EdgeKindText.inheritance
            }
            return source == .protocolType ? EdgeKindText.refinement : EdgeKindText.conformance
        }

        /// The candidate ranges' opening lines of every source.
        private static func blocks(
            _ draft: SyntaxModuleDraft,
            held: [Int: SyntaxModuleDraft.Resolved],
            lines: [SyntaxModuleRendering.Mark: SyntaxModuleRendering.Line]
        ) -> [Key: [SyntaxModuleRendering.Line]] {
            let placed = draft.placedLocals
            var found: [Key: [SyntaxModuleRendering.Line]] = [:]
            for (mark, line) in lines {
                let source: Key? = switch mark {
                case let .slot(place):
                    held[place].map(slotKey)
                case let .twin(index):
                    held[draft.twins[index].place].map(slotKey)
                case let .local(index):
                    localKey(placed[index], index: index, target: line.target, held: held)
                case let .group(index):
                    groupKey(target: line.target, extended: draft.groups[index].extendedType)
                case let .head(inner):
                    extendedSlot(of: inner, draft: draft, held: held)
                        .flatMap { held[$0] }
                        .map { extensionSource($0, at: line, held: held) }
                case .aliased, .groupInner, .groupMember, .localMember, .reference, .shadowUse:
                    nil
                }
                if let source {
                    found[source, default: []].append(line)
                }
            }
            return found
        }

        /// The key of the held slot `type`.
        private static func slotKey(_ type: SyntaxModuleDraft.Resolved) -> Key {
            let module = SyntaxModuleDraft.targetNames[type.target]
            return Key(module: module, typePath: type.path, kindClass: .nominal, localTo: nil)
        }

        /// The key of the placed local numbered `index`, in the target at
        /// `target`.
        private static func localKey(
            _ local: SyntaxModuleDraft.Local,
            index: Int,
            target: Int,
            held: [Int: SyntaxModuleDraft.Resolved]
        ) -> Key {
            Key(
                module: SyntaxModuleDraft.targetNames[target],
                typePath: "Local\(local.name)",
                kindClass: .nominal,
                localTo: enclosing(of: local, index: index, target: target, held: held)
            )
        }

        /// The key of the group of the target at `target` extending
        /// `extended`, as written.
        private static func groupKey(target: Int, extended: String) -> Key {
            let module = SyntaxModuleDraft.targetNames[target]
            return Key(module: module, typePath: extended, kindClass: .extensionGroup, localTo: nil)
        }

        /// Whether `type` can be named from `line`'s file: its family isn't
        /// `private`, or is declared in that file (Spec §2.2's key).
        private static func isVisible(
            _ type: SyntaxModuleDraft.Resolved,
            from line: SyntaxModuleRendering.Line,
            held: [Int: SyntaxModuleDraft.Resolved]
        ) -> Bool {
            guard let root = held[type.root], root.fileScoped else {
                return true
            }
            return root.file == line.file
        }

        /// The type an extension of `type` whose head is at `line` belongs
        /// to: `type` when its file can see it, else the group it forms.
        private static func extensionSource(
            _ type: SyntaxModuleDraft.Resolved,
            at line: SyntaxModuleRendering.Line,
            held: [Int: SyntaxModuleDraft.Resolved]
        ) -> Key {
            isVisible(type, from: line, held: held) ? slotKey(type) : groupKey(target: line.target, extended: type.path)
        }

        /// Every credit: kept references', locals' members' and groups'
        /// members'.
        func credits() -> [Credit] {
            referenceCredits() + localCredits() + groupCredits()
        }

        /// The kept references' credits.
        private func referenceCredits() -> [Credit] {
            draft.keptReferences.flatMap { index, reference -> [Credit] in
                guard let source = held[reference.source], let target = held[reference.target] else {
                    return []
                }
                return spellings(reference.form, index: index, source: source, target: target)
                    .compactMap { credit(from: source, to: target, at: $0.mark, kind: $0.kind) }
            }
        }

        /// Where a kept reference of `form` numbered `index` spells its
        /// target, and the kind each spelling gives.
        private func spellings(
            _ form: SyntaxModuleDraft.Form,
            index: Int,
            source: SyntaxModuleDraft.Resolved,
            target: SyntaxModuleDraft.Resolved
        ) -> [(mark: SyntaxModuleRendering.Mark, kind: String?)] {
            let mark = SyntaxModuleRendering.Mark.reference(index)
            let isProtocol = source.kind == .protocolType
            switch form {
            case .stored:
                return [(mark, memberKind(of: source))]
            case .signature:
                return [(mark, declared(EdgeKindText.signature, in: source))]
            case .body:
                return [(mark, isProtocol ? EdgeKindText.body : declared(EdgeKindText.body, in: source))]
            case .alias:
                let member = (SyntaxModuleRendering.Mark.aliased(index), memberKind(of: source))
                return isProtocol ? [member] : [(mark, declared(EdgeKindText.typealiasTarget, in: source)), member]
            case .inherit:
                return [(mark, agreed(source, target).flatMap { declared($0, in: source) })]
            case .conformance:
                // Its extension is in the slot's own file, so it is the
                // slot's, never a group's.
                return [(mark, agreed(source, target))]
            case .extensionMember:
                return [(mark, nil)]
            }
        }

        /// The credit of a spelling at `mark` from `source` to `target`;
        /// nil when it gives no edge.
        private func credit(
            from source: SyntaxModuleDraft.Resolved,
            to target: SyntaxModuleDraft.Resolved,
            at mark: SyntaxModuleRendering.Mark,
            kind: String?
        ) -> Credit? {
            guard let line = lines[mark], source.target == target.target,
                  Self.isVisible(target, from: line, held: held) else {
                return nil
            }
            let naming = lines[.head(mark)].map { Self.extensionSource(source, at: $0, held: held) }
                ?? Self.slotKey(source)
            guard naming.kindClass == .extensionGroup || source.root != target.root else {
                return nil
            }
            return credit(from: naming, to: Self.slotKey(target), at: line, kind: kind)
        }

        /// The credit from `source` to `target` spelled at `line`.
        private func credit(
            from source: Key,
            to target: Key,
            at line: SyntaxModuleRendering.Line,
            kind: String?
        ) -> Credit {
            let sure = (blocks[source] ?? []).allSatisfy { block in
                block.file == line.file || spans.surelyOutside(line, block: block)
            }
            return Credit(
                source: source,
                target: target,
                kind: kind,
                place: Place(file: draft.path(of: line), line: line.line),
                certain: sure
            )
        }

        /// The placed locals' members' credits: from the local, in its
        /// placed target, to a slot of that target outside its host's
        /// family that its function's file can see.
        private func localCredits() -> [Credit] {
            draft.placedLocals.enumerated().compactMap { index, local in
                guard let declared = lines[.local(index)], let line = lines[.localMember(index)],
                      let target = draft.named(local.target, from: declared.target, held: held),
                      target.target == declared.target, host(of: local, held: held)?.root != target.root,
                      Self.isVisible(target, from: line, held: held) else {
                    return nil
                }
                let kind = local.form == .signature ? EdgeKindText.signature : EdgeKindText.storedProperty
                let source = Self.localKey(local, index: index, target: declared.target, held: held)
                return credit(from: source, to: Self.slotKey(target), at: line, kind: kind)
            }
        }

        /// The placed groups' members' credits: from the group to a slot
        /// of its target that its file can see, a parameter's type.
        private func groupCredits() -> [Credit] {
            draft.groups.enumerated().compactMap { index, group in
                guard group.module < draft.targetCount, let line = lines[.groupMember(index)],
                      let target = draft.named(group.target, from: group.module, held: held),
                      target.target == group.module, Self.isVisible(target, from: line, held: held) else {
                    return nil
                }
                let source = Self.groupKey(target: group.module, extended: group.extendedType)
                return credit(from: source, to: Self.slotKey(target), at: line, kind: EdgeKindText.signature)
            }
        }

        /// The kind SwiftCodeMetrics merges the held `type` to: its first
        /// declaration's (`types(of:)`).
        private func mergedKind(of type: SyntaxModuleDraft.Resolved) -> SyntaxModuleDraft.Kind {
            kinds[Self.slotKey(type)].flatMap(SyntaxModuleDraft.Kind.init(rawValue:)) ?? type.kind
        }

        /// `kind`, given by a spelling in `source`'s own declaration: nil
        /// when that declaration isn't the one read first.
        private func declared(_ kind: String, in source: SyntaxModuleDraft.Resolved) -> String? {
            mergedKind(of: source) == source.kind ? kind : nil
        }

        /// The kind a member of form `stored` gives from `source`: a case
        /// payload in an enum, a stored property in a struct, class or
        /// actor, and in a protocol a property requirement's type, a
        /// `signature` (Spec, "Changes made during the v0.3
        /// implementation", first review round: "a protocol's requirement
        /// signatures (parameter, result, `throws` and property types) are
        /// `signature` references").
        private func memberKind(of source: SyntaxModuleDraft.Resolved) -> String? {
            switch source.kind {
            case .protocolType:
                declared(EdgeKindText.signature, in: source)
            case .enumType:
                declared(EdgeKindText.casePayload, in: source)
            case .actorType, .classType, .structType:
                declared(EdgeKindText.storedProperty, in: source)
            }
        }

        /// The clause kind `source` naming `target` gives, when their
        /// declared and merged kinds give the same; else nil.
        private func agreed(_ source: SyntaxModuleDraft.Resolved, _ target: SyntaxModuleDraft.Resolved) -> String? {
            let byDeclaration = Self.clauseKind(source.kind, target.kind)
            guard byDeclaration == Self.clauseKind(mergedKind(of: source), mergedKind(of: target)) else {
                return nil
            }
            return byDeclaration
        }
    }
}

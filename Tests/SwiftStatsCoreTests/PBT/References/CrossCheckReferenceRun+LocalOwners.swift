//
//  CrossCheckReferenceRun+LocalOwners.swift
//  SwiftStatsCoreTests
//
//  Rule 13's owner of a local type L (design §6.3 row 13, erratum E5; step
//  11's review, finding 1), from the row's words: the type M7 credits with
//  the mentions in L's stored properties.
//  - If L's `localTo` names a function record with a type path, that
//    record's type (its module, type path and type file).
//  - Else, going out from L's primary type record through the type records
//    of its module and file that hold it, innermost first, and passing over
//    the primary records of the syntax types with L's `localTo` (L and the
//    local types it is nested in): the first record met, if it is a type's,
//    decides, and the owner is the one key whose syntax types have it as
//    primary record (none when no key or two do); records with one range
//    are met together, and a type's among them wins over an extension's.
//    When those syntax types are local themselves, and L is in a stored
//    property's initial value or attributes, M7 has no record of theirs to
//    count from: their own owner is L's too, or they are when they have
//    none by the last rule but one below (issue 189).
//  - Else (an extension's record, or none), the records up the `localTo`
//    record's `parentKey` chain: the first with a type path gives it.
//  - Else, when the first records met are an extension's, the type the
//    extension extends, as M7 credits an extension's head (the audit's
//    findings 1 and 5): a syntax type of the record's target, nominal and
//    not local, whose type path is the record's name, preferring one
//    file-scoped in the record's file to one with no type file; the owner
//    is the one such type the records name, none when they name none or
//    two.
//  - Else, when L is in no function and no type but local ones, in
//    top-level code or a global's initial value or attributes, M7 has only
//    the outermost local type to credit: it owns the types nested in it.
//  - Else none.
//  Holders of one identity with different owners give it none.
//

extension CrossCheckReferenceRun {
    /// Which of the steps above gives a local type its owner.
    enum OwnerStep: Sendable {
        /// The `localTo` record's type path.
        case record
        /// The first enclosing records, a type's among them.
        case enclosingType
        /// The owner of the local type those records are.
        case enclosingOwner
        /// The `parentKey` chain.
        case parentChain
        /// The type an extension's record names.
        case extendedType
        /// The local type L is nested in, outside every function and type.
        case outermostLocal
    }

    /// `localTo`'s parts, split at " / ", with every name in backticks
    /// taken out: a raw name may hold any text.
    static func parts(of localTo: String) -> [String] {
        localTo.replacing(/`[^`]*`/, with: "").components(separatedBy: " / ")
    }

    /// Whether the part of `localTo` after the last ` / ` names a stored
    /// property: its initial value or its attributes, not a type's own.
    static func isInStoredProperty(_ localTo: String) -> Bool {
        guard let last = parts(of: localTo).last else {
            return false
        }
        return [" = <initializer>", " <attributes>"].contains(where: last.contains)
    }

    /// Every local nominal syntax identity's owner, nil when it has none.
    func localOwners() -> [CrossCheckReference.Identity: Key?] {
        agreed(owner(ofLocal:), else: nil)
    }

    /// The local types around each by a stored property, from the one whose
    /// property declares it outwards.
    func localSurroundings() -> [CrossCheckReference.Identity: Set<Key>] {
        agreed({ Set(surroundings(of: $0)) }, else: [])
    }

    /// Every local nominal syntax identity with what `answer` gives its
    /// holders; `other` when they differ.
    private func agreed<Answer: Equatable>(
        _ answer: (CrossCheckReference.SyntaxType) -> Answer,
        else other: Answer
    ) -> [CrossCheckReference.Identity: Answer] {
        var answers: [CrossCheckReference.Identity: [Answer]] = [:]
        for holder in facts.syntaxTypes where !holder.identity.key.isGroup && !holder.identity.localTo.isEmpty {
            answers[holder.identity, default: []].append(answer(holder))
        }
        return answers.mapValues { found in
            let first = found[0]
            return found.allSatisfy { $0 == first } ? first : other
        }
    }

    /// The owner of the local syntax type `holder`.
    func owner(ofLocal holder: CrossCheckReference.SyntaxType) -> Key? {
        ownerStep(ofLocal: holder)?.key
    }

    /// The local type whose stored property declares the local syntax type
    /// `holder`, when one does.
    func surrounding(_ holder: CrossCheckReference.SyntaxType) -> Key? {
        guard typeOf(function: holder.identity.localTo) == nil,
              Self.isInStoredProperty(holder.identity.localTo) else {
            return nil
        }
        let around = standing(on: firstEnclosing(holder).filter { !$0.isExtension })
        let keys = Set(around.map(\.identity.key))
        return around.contains { !$0.identity.localTo.isEmpty } && keys.count == 1 ? keys.first : nil
    }

    /// The keys of the local types around `holder` by a stored property,
    /// outwards, each type asked once.
    private func surroundings(of holder: CrossCheckReference.SyntaxType) -> [Key] {
        var (found, asked, next) = ([Key](), [CrossCheckReference.SyntaxType](), [holder])
        while let type = next.popLast() {
            asked.append(type)
            if let key = surrounding(type) {
                found.append(key)
                next += standing(on: firstEnclosing(type).filter { !$0.isExtension }).filter { other in
                    !other.identity.localTo.isEmpty && !asked.contains(other) && !next.contains(other)
                }
            }
        }
        return found
    }

    /// When the local syntax type `holder` is in top-level code or in a
    /// global's initial value or attributes, in no function and no type but
    /// those it is nested in: the outermost of these, or itself.
    private func outermostAtTopLevel(_ holder: CrossCheckReference.SyntaxType) -> Key? {
        let parts = Self.parts(of: holder.identity.localTo)
        guard parts.count == 1, firstEnclosing(holder).isEmpty,
              Self.isInStoredProperty(parts[0]) || parts[0].contains("::<top-level code>"),
              let own = primaryRecord(of: holder) else {
            return nil
        }
        let nest = facts.syntaxTypes.compactMap { other -> (key: Key, start: CrossCheckReference.Position)? in
            guard !other.identity.key.isGroup, other.identity.localTo == holder.identity.localTo,
                  other.identity.key.module == holder.identity.key.module,
                  let record = primaryRecord(of: other), record.file == own.file,
                  record.start <= own.start, own.end <= record.end else {
                return nil
            }
            return (other.identity.key, record.start)
        }
        let first = nest.map(\.start).min()
        let keys = Set(nest.filter { $0.start == first }.map(\.key))
        return keys.count == 1 ? keys.first : nil
    }

    /// The nominal syntax types whose primary record is one of `records`.
    private func standing(on records: [CrossCheckReference.TypeRecord]) -> [CrossCheckReference.SyntaxType] {
        facts.syntaxTypes.filter { other in
            !other.identity.key.isGroup && primaryRecord(of: other).map(records.contains) == true
        }
    }

    /// The owner of the local syntax type `holder` and which of the steps
    /// above gives it.
    func ownerStep(ofLocal holder: CrossCheckReference.SyntaxType) -> (key: Key, step: OwnerStep)? {
        ownerStep(ofLocal: holder, from: [])
    }

    /// The same, `path` being the local types whose owner it is asked for.
    private func ownerStep(
        ofLocal holder: CrossCheckReference.SyntaxType,
        from path: [CrossCheckReference.SyntaxType]
    ) -> (key: Key, step: OwnerStep)? {
        let scope = holder.identity.localTo
        if let key = typeOf(function: scope) {
            return (key, .record)
        }
        let first = firstEnclosing(holder)
        let types = first.filter { !$0.isExtension }
        if !types.isEmpty {
            let standing = standing(on: types)
            guard let key = standing.first?.identity.key, standing.allSatisfy({ $0.identity.key == key }) else {
                return nil
            }
            let locals = standing.filter { !$0.identity.localTo.isEmpty }
            guard surrounding(holder) != nil else {
                return (key, .enclosingType)
            }
            let asked = path + [holder]
            let owners = locals.map { local in
                asked.contains(local)
                    ? nil
                    : ownerStep(ofLocal: local, from: asked)?.key ?? outermostAtTopLevel(local)
            }
            return Set(owners).count == 1 ? owners[0].map { ($0, .enclosingOwner) } : nil
        }
        var seen: Set<String> = [scope]
        var next = facts.functionTypes[scope]?.parentKey
        while let function = next, seen.insert(function).inserted {
            if let key = typeOf(function: function) {
                return (key, .parentChain)
            }
            next = facts.functionTypes[function]?.parentKey
        }
        let named = Set(first.compactMap(extended(by:)))
        if named.count == 1 {
            return named.first.map { ($0, .extendedType) }
        }
        let outermost = outermostAtTopLevel(holder)
        return outermost == holder.identity.key ? nil : outermost.map { ($0, .outermostLocal) }
    }

    /// The type the extension record `record` extends, in its own target:
    /// a nominal syntax type that isn't local, with the record's name as
    /// type path and its file as type file, else with none; nil when there
    /// is neither.
    func extended(by record: CrossCheckReference.TypeRecord) -> Key? {
        let candidates = facts.syntaxTypes.filter { other in
            !other.identity.key.isGroup && other.identity.localTo.isEmpty
                && other.identity.key.module == record.module && other.identity.key.typePath == record.name
        }
        .map(\.identity.key)
        return candidates.first { $0.typeFile == record.file } ?? candidates.first(where: \.typeFile.isEmpty)
    }

    /// The type of the function record `function`, when it has a type path.
    func typeOf(function: String) -> Key? {
        guard let record = facts.functionTypes[function], let path = record.typePath, !path.isEmpty else {
            return nil
        }
        return Key(module: record.module, typePath: path, typeFile: record.typeFile, isGroup: false)
    }

    /// The innermost type records holding `holder`'s primary record, all of
    /// one range, past `holder`'s own path; none when nothing holds it.
    func firstEnclosing(_ holder: CrossCheckReference.SyntaxType) -> [CrossCheckReference.TypeRecord] {
        guard let own = primaryRecord(of: holder) else {
            return []
        }
        let siblings = facts.syntaxTypes.filter { other in
            other.identity.localTo == holder.identity.localTo && other.identity.key.module == holder.identity.key.module
                && !other.identity.key.isGroup
        }
        let path = siblings.compactMap(primaryRecord(of:))
        let holding = (records[own.file] ?? []).filter { record in
            record.module == holder.identity.key.module && !path.contains(record)
                && record.start <= own.start && own.end <= record.end
        }
        let ordered = holding.sorted { lhs, rhs in
            lhs.start != rhs.start ? lhs.start > rhs.start : lhs.end < rhs.end
        }
        guard let innermost = ordered.first else {
            return []
        }
        return ordered.filter { $0.start == innermost.start && $0.end == innermost.end }
    }
}

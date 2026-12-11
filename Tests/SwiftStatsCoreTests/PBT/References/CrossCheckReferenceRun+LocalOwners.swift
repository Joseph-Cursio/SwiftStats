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
//  - Else (an extension's record, or none), the records up the `localTo`
//    record's `parentKey` chain: the first with a type path gives it.
//  - Else, when the first records met are an extension's, the type the
//    extension extends, as M7 credits an extension's head (the audit's
//    findings 1 and 5): a syntax type of the record's target, nominal and
//    not local, whose type path is the record's name, preferring one
//    file-scoped in the record's file to one with no type file; the owner
//    is the one such type the records name, none when they name none or
//    two.
//  - Else none.
//  Holders of one identity with different owners give it none.
//

extension CrossCheckReferenceRun {
    /// Which of the four steps above gives a local type its owner.
    enum OwnerStep: Sendable {
        /// The `localTo` record's type path.
        case record
        /// The first enclosing records, a type's among them.
        case enclosingType
        /// The `parentKey` chain.
        case parentChain
        /// The type an extension's record names.
        case extendedType
    }

    /// Every local nominal syntax identity's owner, nil when it has none.
    func localOwners() -> [CrossCheckReference.Identity: Key?] {
        var answers: [CrossCheckReference.Identity: [Key?]] = [:]
        for holder in facts.syntaxTypes where !holder.identity.key.isGroup && !holder.identity.localTo.isEmpty {
            answers[holder.identity, default: []].append(owner(ofLocal: holder))
        }
        return answers.mapValues { found in
            let first = found[0]
            return found.allSatisfy { $0 == first } ? first : nil
        }
    }

    /// The owner of the local syntax type `holder`.
    func owner(ofLocal holder: CrossCheckReference.SyntaxType) -> Key? {
        ownerStep(ofLocal: holder)?.key
    }

    /// The owner of the local syntax type `holder` and which of the four
    /// steps above gives it.
    func ownerStep(ofLocal holder: CrossCheckReference.SyntaxType) -> (key: Key, step: OwnerStep)? {
        let scope = holder.identity.localTo
        if let key = typeOf(function: scope) {
            return (key, .record)
        }
        let first = firstEnclosing(holder)
        let types = first.filter { !$0.isExtension }
        if !types.isEmpty {
            let standing = facts.syntaxTypes.filter { other in
                !other.identity.key.isGroup && primaryRecord(of: other).map(types.contains) == true
            }
            let keys = Set(standing.map(\.identity.key))
            return keys.count == 1 ? keys.first.map { ($0, .enclosingType) } : nil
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
        return named.count == 1 ? named.first.map { ($0, .extendedType) } : nil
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

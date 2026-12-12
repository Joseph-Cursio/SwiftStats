//
//  SyntaxDraftPBT+TypeChecks.swift
//  SwiftStatsCoreTests
//
//  The shared check of `storedTypesAreTheDraftsTypes` (M7b PBT round 2,
//  R2.1), stating its law once and recording an issue per part that
//  fails: no warning; each stored local's `localTo` text names one of the
//  model's functions, one to one; the stored identities are the model's,
//  none stored twice; and each type's `typeFile`, kind, `isTest`, file and
//  line are the model's. Texts that may be NFD (a `localTo`, a file, a
//  `typeFile`) are compared by their Unicode scalars.
//

@testable import SwiftStatsCore
import Testing

extension SyntaxDraftPBT {
    /// The model's types and the scan's, each by the model's key.
    private struct Keyed {
        /// The model's types by key.
        let expected: [SyntaxDraftModel.Key: SyntaxDraftModel.StoredType]
        /// The stored types by key.
        let stored: [SyntaxDraftModel.Key: SyntaxTypeValues]
    }

    /// Whether `lhs` and `rhs` are one text by their Unicode scalars, not
    /// by `String`'s canonical equivalence.
    static func spelledAlike(_ lhs: String, _ rhs: String) -> Bool {
        lhs.unicodeScalars.elementsEqual(rhs.unicodeScalars)
    }

    /// `type`, readable: every field the law compares, as spelled.
    static func describe(_ type: SyntaxTypeValues) -> String {
        "\(type.module).\(type.typePath) [\(type.kindClass.rawValue) \(type.kind.rawValue)"
            + "\(type.isTest ? ", test" : "")] localTo '\(type.localTo)' typeFile '\(type.typeFile)' "
            + "at \(type.file):\(type.line)"
    }

    /// `type`'s key in the model's terms, its `localTo` text read through
    /// `functions` by its Unicode scalars; a text `functions` lacks gives
    /// no function.
    static func key(
        of type: SyntaxTypeValues,
        functions: [[Unicode.Scalar]: SyntaxDraftModel.Enclosing]
    ) -> SyntaxDraftModel.Key {
        SyntaxDraftModel.Key(
            module: type.module,
            typePath: type.typePath,
            kindClass: type.kindClass == .group ? .extensionGroup : .nominal,
            localTo: type.localTo.isEmpty ? nil : functions[Array(type.localTo.unicodeScalars)]
        )
    }

    /// Whether the types `stored` and the warnings `warnings` a scan of
    /// `draft` gave are `SyntaxDraftModel`'s types and no warning (design
    /// §2.3, §3.2–§3.7). Records an issue for each part that fails.
    static func checkTypes(
        of draft: SyntaxModuleDraft,
        stored: [SyntaxTypeValues],
        warnings: [ScanWarning]
    ) -> Bool {
        let expected = SyntaxDraftModel.types(of: draft)
        var passed = true
        for warning in warnings {
            Issue.record("the scan warned: \(warning.file ?? "no file"): \(warning.message)")
            passed = false
        }
        let (functions, mapped) = localFunctions(stored: stored, expected: expected)
        passed = mapped && passed
        guard let keyed = keyed(expected: expected, stored: stored, functions: functions) else {
            return false
        }
        for (key, type) in keyed.expected.sorted(by: { SyntaxDraftModel.StoredType.precedes($0.value, $1.value) }) {
            guard let found = keyed.stored[key] else {
                Issue.record("the model's type isn't stored: \(type)")
                passed = false
                continue
            }
            passed = checkFields(type, found) && passed
        }
        let extra = keyed.stored.filter { keyed.expected[$0.key] == nil }.map { describe($0.value) }.sorted()
        for type in extra {
            Issue.record("a stored type the model doesn't give: \(type)")
        }
        return passed && extra.isEmpty
    }

    /// The model's function each stored local's `localTo` text names: the
    /// one enclosing the model's local of the same target, path, file and
    /// line (the text itself is SwiftStats' key, design §3.4, which the
    /// model leaves open). Records an issue, and gives `false`, for a
    /// stored local that matches no model local or several, and for a
    /// text naming two functions or a function named by two texts. Texts
    /// are told apart by their Unicode scalars, not by `String`'s canonical
    /// equivalence: a `localTo` may end in an NFD file name.
    static func localFunctions(
        stored: [SyntaxTypeValues],
        expected: [SyntaxDraftModel.StoredType]
    ) -> (functions: [[Unicode.Scalar]: SyntaxDraftModel.Enclosing], mapped: Bool) {
        var functions: [[Unicode.Scalar]: SyntaxDraftModel.Enclosing] = [:]
        var texts: [SyntaxDraftModel.Enclosing: String] = [:]
        var mapped = true
        for type in stored where type.localTo.isEmpty == false {
            let candidates = expected.compactMap { model -> SyntaxDraftModel.Enclosing? in
                guard let function = model.localTo, model.module == type.module, model.typePath == type.typePath,
                      spelledAlike(model.file, type.file), model.line == type.line else {
                    return nil
                }
                return function
            }
            guard candidates.count == 1, let function = candidates.first else {
                Issue.record("a stored local matches \(candidates.count) of the model's locals: \(describe(type))")
                mapped = false
                continue
            }
            let scalars = Array(type.localTo.unicodeScalars)
            if let known = functions[scalars], known != function {
                Issue.record("the localTo '\(type.localTo)' names two functions: \(known) and \(function)")
                mapped = false
            }
            if let known = texts[function], spelledAlike(known, type.localTo) == false {
                Issue.record("the function \(function) has two localTo texts: '\(known)' and '\(type.localTo)'")
                mapped = false
            }
            functions[scalars] = function
            texts[function] = type.localTo
        }
        return (functions, mapped)
    }

    /// `expected` and `stored` by key, or nil when either holds a key
    /// twice, recording an issue for each such key.
    private static func keyed(
        expected: [SyntaxDraftModel.StoredType],
        stored: [SyntaxTypeValues],
        functions: [[Unicode.Scalar]: SyntaxDraftModel.Enclosing]
    ) -> Keyed? {
        var model: [SyntaxDraftModel.Key: SyntaxDraftModel.StoredType] = [:]
        var unique = true
        for type in expected {
            if let first = model[type.key] {
                Issue.record("the model gives two types one key: \(first) and \(type)")
                unique = false
            }
            model[type.key] = type
        }
        var scanned: [SyntaxDraftModel.Key: SyntaxTypeValues] = [:]
        for type in stored {
            let key = key(of: type, functions: functions)
            if let first = scanned[key] {
                Issue.record("two stored types have one identity: \(describe(first)) and \(describe(type))")
                unique = false
            }
            scanned[key] = type
        }
        return unique ? Keyed(expected: model, stored: scanned) : nil
    }

    /// Whether `found`, stored under `type`'s key, has `type`'s
    /// `typeFile`, kind, `isTest`, file and line, texts by their Unicode
    /// scalars. Records an issue for each field that differs.
    static func checkFields(_ type: SyntaxDraftModel.StoredType, _ found: SyntaxTypeValues) -> Bool {
        let fields: [(same: Bool, stored: String)] = [
            (type.typeFile.admits(found.typeFile), "typeFile '\(found.typeFile)'"),
            (type.kind == found.kind.rawValue, "kind \(found.kind.rawValue)"),
            (type.isTest == found.isTest, "isTest \(found.isTest)"),
            (spelledAlike(type.file, found.file), "file \(found.file)"),
            (type.line == found.line, "line \(found.line)")
        ]
        for field in fields where field.same == false {
            Issue.record("\(type): stored with \(field.stored)")
        }
        return fields.allSatisfy(\.same)
    }
}

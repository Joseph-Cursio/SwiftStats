//
//  SyntaxDraftModel+Types.swift
//  SwiftStatsCoreTests
//
//  The values `SyntaxDraftModel` gives (M7b design §2.3, §3.6) and the two
//  orders it places them by, derived here from the M7b design's "Two
//  orders" (code point order: Unicode scalars, one by one; `NFC.precedes`:
//  the UTF-8 bytes of the NFC spellings), not taken from the product's
//  `CodePointOrder` and `NFC.precedes`, so a defect planted in either
//  moves the product and not the model. The model shares only the
//  repository's normaliser, `NFC.normalized`, which `NFCTests` pins with
//  fixed bytes, as `MergeModel` does.
//

@testable import SwiftStatsCore

/// The model's values and orders.
extension SyntaxDraftModel {
    /// A syntax type's kind class (M7b design §3.6).
    enum KindClass: String, Hashable, Sendable {
        /// An extension group.
        case extensionGroup
        /// A struct, class, enum, protocol or actor, local or not.
        case nominal
    }

    /// A value the cited sections decide, or don't.
    enum Clause: Hashable, Sendable, CustomStringConvertible {
        /// Decided: exactly this.
        case specified(String)
        /// Not decided: a property checks the type's presence only.
        case unspecified

        /// The clause, readable.
        var description: String {
            switch self {
            case let .specified(value):
                "'\(value)'"
            case .unspecified:
                "unspecified"
            }
        }

        /// Whether `value` meets the clause.
        func admits(_ value: String) -> Bool {
            switch self {
            case let .specified(expected):
                expected.unicodeScalars.elementsEqual(value.unicodeScalars)
            case .unspecified:
                true
            }
        }
    }

    /// The function a local type is declared in, its `localTo` (M7b design
    /// §3.4), named by where the draft put it: the text of its key is
    /// unspecified here.
    struct Enclosing: Hashable, Sendable, CustomStringConvertible {
        /// Its target's name.
        let module: String
        /// The path of the slot it is a method of; nil for a free function.
        let host: String?
        /// Its name, `local<n>`.
        let function: String

        /// The function, readable.
        var description: String {
            "\(module).\(host.map { $0 + "." } ?? "")\(function)()"
        }
    }

    /// What tells two stored types apart in the model: the identity key
    /// (M7b design §3.6) less `typeFile`, which these parts decide.
    struct Key: Hashable, Sendable {
        /// The target name.
        let module: String
        /// The dotted path.
        let typePath: String
        /// Nominal or group.
        let kindClass: KindClass
        /// The enclosing function of a local type.
        let localTo: Enclosing?
    }

    /// One syntax type the scan should store. Its synthesized `==` reads
    /// texts by canonical equivalence, as `String`'s does, so a comparison
    /// that must tell an NFD path from its NFC spelling compares
    /// `description`'s scalars.
    struct StoredType: Hashable, Sendable, CustomStringConvertible {
        /// Its target's name (M7b design §1.2).
        let module: String
        /// Its dotted path (§3.6 `typePath`).
        let typePath: String
        /// Its file when file-scoped, else '' (§3.6 `typeFile`).
        let typeFile: Clause
        /// Nominal or group (§3.6 `kindClass`).
        let kindClass: KindClass
        /// A local type's enclosing function; nil for any other (§3.6
        /// `localTo`, '').
        let localTo: Enclosing?
        /// `actor`, `class`, `enum`, `protocol`, `struct` or
        /// `extension_group` (§2.3 `kind`).
        let kind: String
        /// Whether its target is a test target (§2.3 `isTest`).
        let isTest: Bool
        /// The package-relative path of its primary declaration, or of a
        /// group's first fact (§2.3 `file`).
        let file: String
        /// That declaration's or fact's line, from 1 (§2.3 `line`).
        let line: Int

        /// What tells it apart from the model's other types.
        var key: Key {
            Key(module: module, typePath: typePath, kindClass: kindClass, localTo: localTo)
        }

        /// The type, readable: every field, each text as it is spelled.
        var description: String {
            let local = localTo.map { " in \($0)" } ?? ""
            let test = isTest ? ", test" : ""
            return "\(module).\(typePath) [\(kindClass.rawValue) \(kind)\(test)]\(local) typeFile \(typeFile) "
                + "at \(file):\(line)"
        }

        /// Whether `lhs` is listed before `rhs`: by module, kind class
        /// (groups last), path and enclosing function, in code point order.
        static func precedes(_ lhs: Self, _ rhs: Self) -> Bool {
            listing(lhs).lexicographicallyPrecedes(listing(rhs), by: codePointPrecedes)
        }

        /// The texts `precedes` compares, in turn.
        private static func listing(_ type: Self) -> [String] {
            [type.module, type.kindClass == .nominal ? "0" : "1", type.typePath, type.localTo?.description ?? ""]
        }
    }

    /// Whether `lhs` comes before `rhs` in code point order: by their
    /// Unicode scalars, one by one, a shorter prefix first.
    static func codePointPrecedes(_ lhs: String, _ rhs: String) -> Bool {
        lhs.unicodeScalars.lexicographicallyPrecedes(rhs.unicodeScalars)
    }

    /// The UTF-8 bytes of `text`'s NFC, which `NFC.precedes` orders by.
    static func nfcBytes(_ text: String) -> [UInt8] {
        Array(NFC.normalized(text).utf8)
    }

    /// Whether `lhs` comes before `rhs` in the walk's order (M7b design
    /// §1.3, §3.2 as ruled 2026-12-11): file by its NFC bytes, code point
    /// order breaking ties, then line.
    static func walkPrecedes(_ lhs: (file: String, line: Int), _ rhs: (file: String, line: Int)) -> Bool {
        let lhsBytes = nfcBytes(lhs.file)
        let rhsBytes = nfcBytes(rhs.file)
        guard lhsBytes == rhsBytes else {
            return lhsBytes.lexicographicallyPrecedes(rhsBytes)
        }
        return factPrecedes(lhs, rhs)
    }

    /// Whether `lhs` comes before `rhs` as §2.3 orders a group's facts:
    /// file in code point order, then line (one head a line, so the offset
    /// follows the line).
    static func factPrecedes(_ lhs: (file: String, line: Int), _ rhs: (file: String, line: Int)) -> Bool {
        lhs.file.unicodeScalars.elementsEqual(rhs.file.unicodeScalars)
            ? lhs.line < rhs.line
            : codePointPrecedes(lhs.file, rhs.file)
    }
}

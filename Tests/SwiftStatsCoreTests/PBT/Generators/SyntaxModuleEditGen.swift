//
//  SyntaxModuleEditGen.swift
//  SwiftStatsCoreTests
//
//  Edits of drafted packages, for round 2's source metamorphics
//  (`SyntaxMetamorphicPBT`, design-v2 §4.2 and the R2.6–R2.9 cards), each
//  a `SyntaxModuleEdit`: a draft as `SyntaxModuleGen.drafted` draws it,
//  wrapped with one edit, so `SyntaxModuleGen.drafted` itself never
//  changes and `SyntaxModuleGenTests` doesn't move. A rename's draft may
//  differ (`+RenameAims`): it is sometimes the first of several drafted
//  ones holding a class R2.6 needs, and one chosen for two nested types
//  under different parents gains an extension member on each of the pair
//  whose extension the block wouldn't show, so it can be a draft
//  `drafted` never draws. The edits: a rename (`+Rename`), a move of a
//  declaration to another file of its target (`+Move`), or an addition
//  of fresh types, an import or a reference (`+Additions`). A name an edit
//  gives is vetted first: not a Swift keyword, not a name the rendered
//  text spells (`Int`, `Array`, `String`, `Double`, `Bool`, `Swift`, a
//  local type, a group's struct or an alias), not a module's name (a
//  target's, old or new, its C99 name, or a module a file imports), not a
//  type of SwiftCodeMetrics' bundled platform table or of the fixture
//  table the drafted properties measure with (their types, protocols and
//  XCTest names), and not a name the package already holds, where two
//  spellings of one NFC are one name.
//

import Foundation
import SwiftCodeMetrics
@testable import SwiftStatsCore

/// Generators of edited drafts, and the vetting of the names they give.
enum SyntaxModuleEditGen {
    /// Why a name is refused.
    enum Refusal: String, CaseIterable, Sendable {
        /// A Swift keyword, or a name a dotted path can't end in.
        case keyword = "a Swift keyword"
        /// A module's name.
        case module = "a module name"
        /// A platform table's type, protocol or XCTest name.
        case platform = "a platform type"
        /// A name the rendered text spells for something else.
        case spelled = "a name the text spells"
        /// A name the package already holds, spelled alike.
        case taken = "a name already taken"
        /// A name the package already holds in another normal form.
        case takenInAnotherForm = "a name taken in another normal form"
    }

    /// Swift's reserved words, and the capitalised names a type can't take
    /// or a dotted path can't end in (`Type`, `Protocol`, `Self`, `Any`).
    static let keywords: Set<String> = [
        "Any", "Protocol", "Self", "Type", "_", "as", "associatedtype", "await", "break", "case", "catch", "class",
        "continue", "default", "defer", "deinit", "do", "else", "enum", "extension", "fallthrough", "false",
        "fileprivate", "for", "func", "guard", "if", "import", "in", "init", "inout", "internal", "is", "let", "nil",
        "open", "operator", "precedencegroup", "private", "protocol", "public", "repeat", "rethrows", "return",
        "self", "some", "static", "struct", "subscript", "super", "switch", "throw", "throws", "true", "try",
        "typealias", "var", "where", "while"
    ]
    /// The type names the rendering spells beside the slots' names
    /// (`SyntaxModuleRendering`): the platform types it names, the
    /// external one, and the module a `Shadow`'s use qualifies by.
    static let spelledNames: Set<String> = ["Array", "Bool", "Double", "Int", "String", "Swift"]
    /// The prefixes of the numbered type names the rendering declares: a
    /// local type, a group's struct, a typealias.
    static let spelledPrefixes = ["Alias", "Inner", "Local"]
    /// The modules a drafted file may import beside its package's targets,
    /// and those a toolchain adds.
    static let importedModules: Set<String> = [
        "Darwin", "Foundation", "Swift", "SwiftShims", "XCTest", "_Concurrency", "_StringProcessing"
    ]
    /// The type, protocol and XCTest names of SwiftCodeMetrics' bundled
    /// platform table (as SwiftStats locates it) and of the fixture table
    /// the drafted properties measure with.
    static let platformNames: Set<String> = {
        let tables = [
            PlatformTableLocator.located.table,
            PlatformTableLocator.locate(SyntaxWalkHarness.fixtureTable).table
        ]
        return tables.reduce(into: Set<String>()) { names, table in
            names.formUnion(table.types)
            names.formUnion(table.protocols)
            names.formUnion(table.xcTest)
        }
    }()

    /// Whether a slot named `name` keeps it under a rename: a name the
    /// text spells or a platform type's, so a reference written with it
    /// that doesn't reach the slot names the platform type, as it would
    /// not under another name (round 2's rename probe found renaming
    /// `Bool` turned such a platform name into an external one).
    static func keepsName(_ name: String) -> Bool {
        spelledNames.contains(name) || platformNames.contains(name)
    }

    /// Why `name` may not be given, when `modules` are the package's
    /// module names and `taken` the names it already holds: nil when it
    /// may.
    static func refusal(of name: String, modules: Set<String>, taken: [String]) -> Refusal? {
        if keywords.contains(name) {
            return .keyword
        }
        let numbered = spelledPrefixes.contains { prefix in
            name.hasPrefix(prefix) && name.count > prefix.count && name.dropFirst(prefix.count).allSatisfy(\.isNumber)
        }
        if spelledNames.contains(name) || numbered {
            return .spelled
        }
        if modules.contains(name) || importedModules.contains(name) {
            return .module
        }
        if platformNames.contains(name) {
            return .platform
        }
        if taken.contains(where: { $0.unicodeScalars.elementsEqual(name.unicodeScalars) }) {
            return .taken
        }
        let normalized = name.precomposedStringWithCanonicalMapping
        if taken.contains(where: { $0.precomposedStringWithCanonicalMapping == normalized }) {
            return .takenInAnotherForm
        }
        return nil
    }
}

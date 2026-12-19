//
//  KeyModelDraft.swift
//  SwiftStatsCoreTests
//
//  A snippet for the key model property (PRD §6.1): a type `T<U>`, at the
//  top or nested in `enum Outer`, maybe `private`, and either a member
//  block in its body or an extension of `T` or `Outer.T` (no modifier,
//  `private`, `fileprivate` or `public`), maybe with a generic `where`
//  clause; members are functions (labels, a return type), initialisers
//  (maybe failable) and subscripts (each parameter written with one name
//  or two), each maybe with a `where` clause. A `where` clause holds one
//  to three requirements and maybe a trailing comma. A nested `T` always
//  comes with three private extensions of `Outer`, which declare a local
//  `T` in a short getter, in a closure and in an attribute's argument:
//  they are no `Outer.T`, so they give it no file, and the function of
//  the last is keyed under the attribute's variable. Tokens are written
//  with drawn trivia between them. The expected raw keys come from the
//  draft: `Lib::<path>[ where …]::<declaration>[ where …]`, with no
//  trailing comma (decided 2026-12-01), ` @ <file>` when the extension is
//  `private` or `fileprivate` or the type is file-scoped, and a subscript
//  parameter's label `_` unless it is written with two names.
//

import Testing

/// A snippet drafted by its declarations.
struct KeyModelDraft: Sendable, CustomTestStringConvertible {
    /// A `where` clause: its requirements' indices and whether a comma
    /// ends it.
    struct WhereClause: Sendable {
        /// The requirements, as indices into `requirements`.
        let requirements: [Int]
        /// Whether a trailing comma ends the clause.
        let trailingComma: Bool
    }

    /// The kinds of member.
    enum Kind: Sendable {
        /// A function.
        case function
        /// An initialiser.
        case initializer
        /// A subscript.
        case subscriptDeclaration
    }

    /// A parameter: how its names are written, and its type's index.
    struct Parameter: Sendable {
        /// The name form for `_ x: T`; 0 is one name (`a: T`), 1 two
        /// (`a x: T`).
        static let underscored = 2

        /// 0 for one name (`a: T`), 1 for two (`a x: T`), 2 for `_ x: T`.
        let names: Int
        /// Its type, as an index into `types`.
        let type: Int
    }

    /// A member.
    struct Member: Sendable {
        /// Its kind.
        let kind: Kind
        /// Its parameters.
        let parameters: [Parameter]
        /// A function's return type, as an index into `returns`.
        let returnType: Int
        /// Whether an initialiser is failable.
        let isFailable: Bool
        /// Its `where` clause, or nil.
        let whereClause: WhereClause?
    }

    /// The requirements a `where` clause holds, as written and as keys
    /// render them.
    static let requirements = [["U", ":", "Equatable"], ["U", "==", "Int"], ["Element", ":", "Sendable"]]
    /// The rendered requirements.
    static let renderedRequirements = ["U: Equatable", "U == Int", "Element: Sendable"]
    /// The parameter types.
    static let types = ["Int", "[U]", "String"]
    /// A function's return types; empty for none.
    static let returns = ["", "Int", "U?"]
    /// The first and second names a parameter is written with, by position.
    static let names = [("a", "x"), ("b", "y")]
    /// The private extensions of `Outer` after a nested `T`, each with a
    /// local `T`: in a short getter, in a closure, then in an attribute's
    /// argument, with a function. `@Worn(` is one token: an attribute takes
    /// no trivia inside it there.
    static let localNamesakes = [
        "private", "extension", "Outer", "{", "var", "made", ":", "Int", "{", "struct", "T", "{", "}", "}", "}",
        "private", "extension", "Outer", "{", "static", "let", "kept", "=", "{", "struct", "T", "{", "}", "}", "}",
        "private", "extension", "Outer", "{",
        "@Worn(", "{", "struct", "T", "{", "func", "fit", "(", ")", "{", "}", "}", "}", ")",
        "static", "var", "worn", ":", "Int", "}"
    ]
    /// The raw keys of those extensions' records: the getter, and the
    /// function in the attribute's argument.
    static let namesakeKeys = [
        "Lib::Outer::var made: Int { get } @ " + file,
        "Lib::Outer::static var worn: Int <attributes> @ " + file + " / T::func fit()"
    ]
    /// The file every snippet is collected as.
    static let file = ParsedFileHarness.defaultPath

    /// Whether `T` is nested in `enum Outer`.
    let isNested: Bool
    /// Whether `T` is `private`.
    let isPrivateType: Bool
    /// Whether the members are in an extension, not in `T`'s body.
    let isExtension: Bool
    /// The extension's modifier, or empty.
    let modifier: String
    /// The extension's `where` clause, or nil.
    let extensionWhere: WhereClause?
    /// The members.
    let members: [Member]
    /// The trivia written between tokens, used in turn.
    let trivia: [String]

    /// The type's path.
    var path: String {
        isNested ? "Outer.T" : "T"
    }

    /// Whether the members' keys carry the file.
    var isFileScoped: Bool {
        isPrivateType || (isExtension && ["private", "fileprivate"].contains(modifier))
    }

    /// The snippet's tokens.
    var tokens: [String] {
        let memberTokens = members.indices.flatMap { tokens(of: members[$0], at: $0) }
        let typeTokens = (isPrivateType ? ["private"] : []) + ["struct", "T<U>", "{"]
            + (isExtension ? [] : memberTokens) + ["}"]
        var all = isNested ? ["enum", "Outer", "{"] + typeTokens + ["}"] : typeTokens
        if isExtension {
            all += (modifier.isEmpty ? [] : [modifier]) + ["extension", path]
                + (extensionWhere.map(Self.tokens(of:)) ?? []) + ["{"] + memberTokens + ["}"]
        }
        return all + (isNested ? Self.localNamesakes : [])
    }

    /// The snippet's source: its tokens with the trivia between them.
    var source: String {
        var text = ""
        for (index, token) in tokens.enumerated() {
            text += (index == 0 ? "" : trivia[index % trivia.count]) + token
        }
        return text + "\n"
    }

    /// The members' raw keys, in source order, then those of the records
    /// beside a nested `T`'s local namesakes.
    var expected: [String] {
        let scope = path + (isExtension ? extensionWhere.map { " " + Self.rendered($0) } ?? "" : "")
        let filePart = isFileScoped ? " @ " + Self.file : ""
        return members.indices.map { "Lib::" + scope + "::" + declaration(of: members[$0], at: $0) + filePart }
            + (isNested ? Self.namesakeKeys : [])
    }

    /// The snippet's source, in ASCII.
    var testDescription: String {
        PBTTrace.ascii("snippet \(source.debugDescription)")
    }

    /// `clause` as keys render it: `where` and the requirements, no comma
    /// ending it.
    static func rendered(_ clause: WhereClause) -> String {
        "where " + clause.requirements.map { renderedRequirements[$0] }.joined(separator: ", ")
    }

    /// `clause`'s tokens, with its trailing comma when it has one.
    static func tokens(of clause: WhereClause) -> [String] {
        var written = ["where"]
        for (index, requirement) in clause.requirements.enumerated() {
            written += requirements[requirement]
            if index < clause.requirements.count - 1 || clause.trailingComma {
                written.append(",")
            }
        }
        return written
    }

    /// The tokens of `member`, the `index`th.
    func tokens(of member: Member, at index: Int) -> [String] {
        var parameters: [String] = []
        for (position, parameter) in member.parameters.enumerated() {
            let (first, second) = Self.names[position % Self.names.count]
            let written = [[first], [first, second], ["_", second]][parameter.names]
            parameters += (position == 0 ? [] : [","]) + written + [":", Self.types[parameter.type]]
        }
        let clause = member.whereClause.map(Self.tokens(of:)) ?? []
        switch member.kind {
        case .function:
            let returned = Self.returns[member.returnType]
            return ["func", "f\(index)", "("] + parameters + [")"] + (returned.isEmpty ? [] : ["->", returned])
                + clause + ["{", "}"]

        case .initializer:
            return [member.isFailable ? "init?" : "init", "("] + parameters + [")"] + clause + ["{", "}"]

        case .subscriptDeclaration:
            return ["subscript", "("] + parameters + [")", "->", "Int"] + clause + ["{", "0", "}"]
        }
    }

    /// The declaration part of `member`'s key, the `index`th.
    func declaration(of member: Member, at index: Int) -> String {
        let parameters = member.parameters.enumerated().map { position, parameter in
            let (first, _) = Self.names[position % Self.names.count]
            let label = switch (member.kind, parameter.names) {
            case (_, Parameter.underscored):
                "_"

            case (.subscriptDeclaration, 0):
                "_"

            default:
                first
            }
            return label + ": " + Self.types[parameter.type]
        }
        let list = "(" + parameters.joined(separator: ", ") + ")"
        let clause = member.whereClause.map { " " + Self.rendered($0) } ?? ""
        switch member.kind {
        case .function:
            let returned = Self.returns[member.returnType]
            return "func f\(index)" + list + (returned.isEmpty ? "" : " -> " + returned) + clause

        case .initializer:
            return (member.isFailable ? "init?" : "init") + list + clause

        case .subscriptDeclaration:
            return "subscript" + list + " -> Int" + clause
        }
    }
}

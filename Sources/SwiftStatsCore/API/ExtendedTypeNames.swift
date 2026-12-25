//
//  ExtendedTypeNames.swift
//  SwiftStatsCore
//
//  The names an extension's `where` clause can use alone because the type
//  it extends has them (PRD §7.5): its generic parameters and those of the
//  types around it, its associated types, and the types and typealiases
//  nested in it. Such a name is never the private type the file calls the
//  same, on either side of a requirement: `Coin` is the parameter in
//  `extension Pair where Element == Coin`, for `struct Pair<Element, Coin>`.
//

import SwiftSyntax

/// What an extension of one type can name alone.
struct ExtendedTypeNames {
    /// The names a standard library collection has.
    private static let collection = ["Element", "Index", "Indices", "Iterator", "SubSequence"]
    /// The names of one that an array literal can make.
    private static let literalCollection = collection + ["ArrayLiteralElement"]
    /// The names of the standard library's most extended generic types: the
    /// parameters, which a type nested in one can use alone too, and others.
    private static let standardTypes: [String: (parameters: [String], members: [String])] = [
        "Array": (["Element"], literalCollection),
        "ArraySlice": (["Element"], literalCollection),
        "ContiguousArray": (["Element"], literalCollection),
        "Dictionary": (["Key", "Value"], collection + ["Keys", "Values"]),
        "Optional": (["Wrapped"], []),
        "Result": (["Failure", "Success"], []),
        "Set": (["Element"], literalCollection)
    ]
    /// The names of its most extended protocols. Each but `Sequence` takes
    /// more from the one it inherits, such as what the package adds to that.
    private static let standardProtocols: [String: [String]] = [
        "BidirectionalCollection": collection,
        "Collection": collection,
        "MutableCollection": collection,
        "RandomAccessCollection": collection,
        "RangeReplaceableCollection": collection,
        "Sequence": ["Element", "Iterator"]
    ]

    /// The generic parameters.
    private var parameters: Set<SpelledName> = []
    /// The associated types and what is nested in the type.
    private var members: Set<SpelledName> = []
    /// Whether it may have more, from a superclass or an inherited protocol.
    private(set) var mayInherit = false

    /// No names.
    init() {
        // The properties' initial values are empty.
    }

    /// The names a declaration of the type with `parameters` gives;
    /// `mayInherit` when it may take more from what it inherits.
    init(parameters clause: GenericParameterClauseSyntax?, mayInherit: Bool) {
        parameters = Set(clause?.parameters.map { SpelledName(EscapedPath.bare($0.name.text)) } ?? [])
        self.mayInherit = mayInherit
    }

    /// The names of the standard library's type at `path`, with or without
    /// `Swift` before it; nil for a type that isn't listed.
    static func standard(_ path: String) -> Self? {
        let name = path.hasPrefix("Swift.") ? String(path.dropFirst("Swift.".count)) : path
        var names = Self()
        if let type = standardTypes[name] {
            names.parameters = Set(type.parameters.map(SpelledName.init))
            names.members = Set(type.members.map(SpelledName.init))
        } else if let listed = standardProtocols[name] {
            names.members = Set(listed.map(SpelledName.init))
            names.mayInherit = name != "Sequence"
        } else {
            return nil
        }
        return names
    }

    /// Whether `clause` makes `Self` conform to something, whose names a
    /// protocol or an extension with that `where` clause then has too.
    static func isSelfConstrained(by clause: GenericWhereClauseSyntax?) -> Bool {
        clause?.requirements.contains { requirement in
            let left = requirement.requirement.as(ConformanceRequirementSyntax.self)?.leftType
            return left?.as(IdentifierTypeSyntax.self).map { EscapedPath.bare($0.name.text) } == "Self"
        } ?? false
    }

    /// Whether `name`, without backticks, is one of them.
    func contains(_ name: String) -> Bool {
        let spelled = SpelledName(name)
        return parameters.contains(spelled) || members.contains(spelled)
    }

    /// Adds `name`, declared in the type or an extension of it.
    mutating func insert(_ name: String) {
        members.insert(SpelledName(EscapedPath.bare(name)))
    }

    /// Adds the parameters of `outer`, a type around this one, whose other
    /// names an extension can't use alone.
    mutating func addParameters(of outer: Self) {
        parameters.formUnion(outer.parameters)
    }

    /// Adds the names of `other`, of the same type.
    mutating func formUnion(_ other: Self) {
        parameters.formUnion(other.parameters)
        members.formUnion(other.members)
        mayInherit = mayInherit || other.mayInherit
    }
}

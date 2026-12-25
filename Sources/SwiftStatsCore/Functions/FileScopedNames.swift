//
//  FileScopedNames.swift
//  SwiftStatsCore
//
//  Whether an extension names something only its file can see (PRD §6.1,
//  issue 133). Its members' keys hold its type and `where` clause as
//  written, so when one of the names in them is `private` to the file,
//  another file can write the same text and mean something else: both
//  files' `extension Array where Element == Coin`, each with a `private
//  struct Coin` of its own. Such keys name their file from the start, so a
//  file added later changes none of them.
//
//  Names are looked up as written. One reached another way isn't seen: a
//  type nested in a superclass (`Dog.Tag` for `Animal.Tag`), or one that a
//  protocol the extended type conforms to declares.
//
//  Swift also caps such members' access (PRD §7.5), in fewer cases: when a
//  requirement of the `where` clause is such a name, not when one has it
//  inside another type (`Element == [Coin]`).
//

import SwiftSyntax

/// The names of the types, protocols and typealiases one file declares
/// `private` or `fileprivate`, directly or by nesting inside one.
struct FileScopedNames {
    /// Looks for the names in an extension's type or `where` clause.
    private final class Finder: SyntaxVisitor {
        /// Whether one was found.
        private(set) var isFound = false
        /// What to look for.
        private let names: FileScopedNames
        /// The type whose nested types can be named alone; empty for none.
        private let scope: [String]

        /// A finder of `names`, those nested in the type at `scope` by
        /// their own names too.
        init(names: FileScopedNames, scope: [String]) {
            self.names = names
            self.scope = scope
            super.init(viewMode: .sourceAccurate)
        }

        override func visit(_ node: IdentifierTypeSyntax) -> SyntaxVisitorContinueKind {
            check(TypeSyntax(node))
        }

        override func visit(_ node: MemberTypeSyntax) -> SyntaxVisitorContinueKind {
            check(TypeSyntax(node))
        }

        /// Looks at `type`; the types it is nested in and its generic
        /// arguments are visited after it.
        private func check(_ type: TypeSyntax) -> SyntaxVisitorContinueKind {
            let path = names.path(of: type)
            if path.isEmpty == false {
                isFound = isFound || names.contains(path) || (scope.isEmpty == false && names.contains(scope + path))
            }
            return isFound ? .skipChildren : .visitChildren
        }

        deinit {
            // Nothing to release beyond stored properties.
        }
    }

    /// The module the file is in, which may start a name; nil when unknown.
    private let module: String?
    /// Each path's components, without backticks, as UTF-8 bytes: Swift
    /// tells names apart by them.
    private var paths: Set<[[UInt8]]> = []
    /// Those of `paths` that are types', not typealiases'.
    private var typePaths: Set<[[UInt8]]> = []

    /// No names, in a file of `module`.
    init(module: String?) {
        self.module = module
    }

    /// The bytes of each of `path`'s components.
    private static func bytes(_ path: [String]) -> [[UInt8]] {
        path.map { Array($0.utf8) }
    }

    /// The type on the right of `requirement`. The left is what is being
    /// constrained: the `Key` of `Key == String` is a parameter of the
    /// extended type, whatever else in the file is called that.
    private static func requiredType(_ requirement: GenericRequirementSyntax.Requirement) -> TypeSyntax? {
        switch requirement {
        case .conformanceRequirement(let conformance):
            conformance.rightType

        case .sameTypeRequirement(let sameType):
            sameType.rightType.as(TypeSyntax.self)

        case .layoutRequirement:
            nil
        }
    }

    /// The types `type` is composed of with `&`, out of any parentheses;
    /// `type` itself when it isn't a composition.
    private static func parts(of type: TypeSyntax) -> [TypeSyntax] {
        if let composition = type.as(CompositionTypeSyntax.self) {
            return composition.elements.flatMap { parts(of: $0.type) }
        }
        if let tuple = type.as(TupleTypeSyntax.self), tuple.elements.count == 1, let only = tuple.elements.first {
            return parts(of: only.type)
        }
        return [type]
    }

    /// Adds the declaration at `path`, a type or a typealias, which may
    /// start with the module when it starts with an extension's type
    /// (`extension Lib.Plain`); a type called like the module is no module.
    mutating func insert(_ path: [String], isType: Bool, isInExtension: Bool) {
        let spellings = isInExtension ? [path, withoutModule(path)] : [path]
        paths.formUnion(spellings.map(Self.bytes))
        if isType {
            typePaths.formUnion(spellings.map(Self.bytes))
        }
    }

    /// Whether a requirement of the `where` clause of `node` is one of
    /// them, or a type nested in one, which caps its members' access at
    /// `fileprivate`. As the compiler does, this looks into `&`, but not at
    /// what a type is made of: a generic argument, the element of an array,
    /// an optional or a tuple, a function's types, the protocol of an `any`.
    func areRequired(by node: ExtensionDeclSyntax) -> Bool {
        guard paths.isEmpty == false, let whereClause = node.genericWhereClause else {
            return false
        }
        let scope = path(of: node.extendedType)
        return whereClause.requirements
            .compactMap { Self.requiredType($0.requirement) }
            .flatMap(Self.parts)
            .contains { isOne($0, in: scope) }
    }

    /// Whether `node` names one of them in the type it extends, that type's
    /// generic arguments or its `where` clause. A `where` clause can name
    /// what is nested in the extended type alone; the rest can't.
    func areNamed(by node: ExtensionDeclSyntax) -> Bool {
        guard paths.isEmpty == false else {
            return false
        }
        let extended = Finder(names: self, scope: [])
        extended.walk(node.extendedType)
        guard extended.isFound == false, let whereClause = node.genericWhereClause else {
            return extended.isFound
        }
        let required = Finder(names: self, scope: path(of: node.extendedType))
        required.walk(whereClause)
        return required.isFound
    }

    /// The names `type` is written with, without backticks and generic
    /// arguments, `[Int]` being `Array`; empty when it isn't a name. One
    /// that a module selector takes from another module keeps it
    /// (`Other::Coin`), so it isn't taken for the file's own.
    func path(of type: TypeSyntax) -> [String] {
        if let identifier = type.as(IdentifierTypeSyntax.self) {
            let name = EscapedPath.bare(identifier.name.text)
            if let selector = identifier.moduleSelector.map({ EscapedPath.bare($0.moduleName.text) }),
               selector != module {
                return ["\(selector)::\(name)"]
            }
            return [name]
        }
        if type.is(ArrayTypeSyntax.self) {
            return ["Array"]
        }
        if type.is(DictionaryTypeSyntax.self) {
            return ["Dictionary"]
        }
        if type.is(OptionalTypeSyntax.self) {
            return ["Optional"]
        }
        guard let member = type.as(MemberTypeSyntax.self) else {
            return []
        }
        let base = path(of: member.baseType)
        return base.isEmpty ? [] : base + [EscapedPath.bare(member.name.text)]
    }

    /// Whether `type` is one of them or nested in one that is a type, by
    /// its whole name or, for one nested in the type at `scope`, by the
    /// rest of it. A type reached through a private typealias isn't
    /// private.
    private func isOne(_ type: TypeSyntax, in scope: [String]) -> Bool {
        guard type.is(IdentifierTypeSyntax.self) || type.is(MemberTypeSyntax.self) else {
            return false
        }
        let written = path(of: type)
        guard written.isEmpty == false else {
            return false
        }
        return [[], scope].contains { outer in
            contains(outer + written) || written.indices.dropFirst().contains { count in
                contains(outer + written.prefix(count), in: typePaths)
            }
        }
    }

    /// Whether `path` is one of them, with or without its module.
    private func contains(_ path: [String]) -> Bool {
        contains(path, in: paths)
    }

    /// Whether `path` is in `known`, with or without its module.
    private func contains(_ path: [String], in known: Set<[[UInt8]]>) -> Bool {
        known.contains(Self.bytes(path)) || known.contains(Self.bytes(withoutModule(path)))
    }

    /// `path` without the module it starts with; `path` itself when it
    /// starts with none, or is nothing else.
    private func withoutModule(_ path: [String]) -> [String] {
        guard let module, path.count > 1, path[0].utf8.elementsEqual(module.utf8) else {
            return path
        }
        return Array(path.dropFirst())
    }
}

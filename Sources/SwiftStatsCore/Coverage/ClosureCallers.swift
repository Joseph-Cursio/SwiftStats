//
//  ClosureCallers.swift
//  SwiftStatsCore
//
//  Whether the initialiser a call means can keep a closure passed to it (PRD
//  §7.8, issues 65 and 146), or only call it, its parameter's type being a
//  function's and not `@escaping` (`ClosureTypes`). The initialisers are
//  looked for by type, whichever file and extension they are in, among those
//  the type has, a struct's memberwise one too, and those it inherits from a
//  superclass the package declares. Which the call could mean is told by its
//  arguments' labels and closures (`ClosureArgument`) and by which of them its
//  file can use; one that the coverage data says never ran, or wasn't
//  compiled, isn't meant. When several could be, one that can keep the closure
//  is enough, but not one of whose parameter's type nothing is known: that is
//  seldom a function's (`content: AnyView` beside `content: () -> Content`).
//

import SwiftSyntax

/// The initialisers of the package's types, by what they do with a closure.
struct ClosureCallers {
    /// An initialiser that a call could mean.
    private struct Candidate {
        /// The initialiser.
        let initializer: ClosureInitializer
        /// What it can do with the closure.
        let uses: Set<ClosureUse>
    }

    /// The package's types and typealiases.
    private let scopes: PackageScopes
    /// The initialisers each type or extension of it declares, but for any
    /// that weren't compiled.
    private let initializers: [DeclarationScope: [ClosureInitializer]]
    /// The files, by path.
    private let files: [String: ScopedFile]

    /// The initialisers in `files`, the package's, each with its target,
    /// which ran as often as `counts` says.
    init(files: [(module: String, file: ParsedFile)], counts: EntryCounts) {
        let finders = files.map { DeclarationFinder($0.file, target: $0.module) }
        let found = PackageScopes(finders)
        scopes = found
        self.files = Dictionary(finders.map { ($0.file.path, $0.file) }) { first, _ in first }
        var declared: [DeclarationScope: [ClosureInitializer]] = [:]
        for (source, finder) in zip(files, finders) {
            let compiled = Self.compiled(finder.initializers, of: source.file, in: source.module, counts: counts)
            for (node, runs) in compiled {
                if let type = found.type(around: Syntax(node), in: finder.file) {
                    declared[type, default: []].append(ClosureInitializer(node, in: finder.file, runs: runs))
                }
            }
            let declaring = Set(compiled.compactMap { Self.structure(around: $0.node)?.id })
            for node in finder.types.compactMap({ $0.as(StructDeclSyntax.self) }) where !declaring.contains(node.id) {
                if let type = found.type(around: Syntax(node.memberBlock), in: finder.file) {
                    declared[type, default: []].append(ClosureInitializer(memberwiseOf: node, in: finder.file))
                }
            }
        }
        initializers = declared
    }

    /// Those of `nodes`, initialisers in `file`, of the target `target`, that
    /// were compiled as far as `counts` says, each with how often it ran. One
    /// in an `#if` without a count wasn't, in a target that has some.
    private static func compiled(
        _ nodes: [InitializerDeclSyntax],
        of file: ParsedFile,
        in target: String,
        counts: EntryCounts
    ) -> [(node: InitializerDeclSyntax, runs: Int64?)] {
        guard nodes.isEmpty == false, counts.hasEntries(for: target) else {
            return nodes.map { ($0, nil) }
        }
        let context = SourceDecoding.context(
            of: file,
            module: target,
            isTestTarget: false,
            testCaseClasses: [],
            typeAccess: SourceDecoding.typeAccess(of: [])
        )
        return nodes.compactMap { node in
            let runs = node.body.flatMap { body in
                let start = body.positionAfterSkippingLeadingTrivia
                return counts.count(at: context.position(context.converter.location(for: start)), in: file.path)
            }
            let isLeftOut = runs == nil && node.body != nil && ClosureInitializer.isConditional(Syntax(node))
            return isLeftOut ? nil : (node, runs)
        }
    }

    /// The struct whose own declaration holds the initialiser `node`, which
    /// so has no memberwise one; nil for one in an extension.
    private static func structure(around node: InitializerDeclSyntax) -> StructDeclSyntax? {
        var current = node.parent
        while let ancestor = current {
            if ancestor.isProtocol(DeclGroupSyntax.self) {
                return ancestor.as(StructDeclSyntax.self)
            }
            current = ancestor.parent
        }
        return nil
    }

    /// The path of the type or extension around `node`, without the name of
    /// `module`, the module it is in; empty outside any.
    static func typePath(around node: Syntax, in module: String) -> [String] {
        var path: [String] = []
        var current = node.parent
        while let ancestor = current {
            if let extended = ancestor.as(ExtensionDeclSyntax.self)?.extendedType {
                path = CallReferenceBuilder.path(of: extended) + path
            } else if ancestor.isProtocol(DeclGroupSyntax.self),
                      let name = ancestor.asProtocol(NamedDeclSyntax.self)?.name {
                path.insert(CallSignature.name(of: name), at: 0)
            }
            current = ancestor.parent
        }
        return path.count > 1 && path.first == module ? Array(path.dropFirst()) : path
    }

    /// The initialisers that `argument`, a closure in a call in `file` that
    /// builds the type `scope`, could go to: its own, and those it inherits,
    /// but for any that one of its own with the same labels may override. One
    /// that overrides nothing hides none: Swift takes the inherited one when
    /// that alone can keep the closure. A class inherits its superclass's when
    /// it declares no designated one, not even in an `#if` that may be
    /// compiled, and the convenience ones when it overrides every designated
    /// one, but not where its module can't see each of those; `seen` are its
    /// subclasses.
    private func candidates(
        for argument: ClosureArgument,
        building scope: DeclarationScope,
        from file: ScopedFile,
        seen: Set<DeclarationScope> = []
    ) -> [Candidate] {
        let declared = initializers[scope] ?? []
        let own = declared
            .filter { $0.runs != 0 && scopes.canUse($0.visibility, from: file) }
            .map { Candidate(initializer: $0, uses: argument.uses(for: parameters(of: $0))) }
            .filter { $0.uses.isEmpty == false }
        guard seen.contains(scope) == false, let superclass = scopes.superclass(of: scope) else {
            return own
        }
        let designated = designated(of: superclass)
        let isWhole = designated.allSatisfy { one in
            one.visibility.file.module == scope.module || one.visibility.level >= .public
        }
        let inherited = candidates(for: argument, building: superclass, from: file, seen: seen.union([scope]))
            .filter { one in
                one.initializer.isPrivate == false && (isWhole || one.initializer.isConvenience == false)
                    && own.contains { mine in
                        mine.initializer.isOverriding && mine.initializer.labels == one.initializer.labels
                    } == false
            }
        guard declared.contains(where: { $0.isConvenience == false }) else {
            return own + inherited
        }
        return overridesAll(designated, among: declared)
            ? own + inherited.filter(\.initializer.isConvenience)
            : own
    }

    /// The parameters of `initializer`, with what is seen of their types.
    private func parameters(of initializer: ClosureInitializer) -> [ClosureParameter] {
        let types = ClosureTypes(scopes: scopes)
        return initializer.parameters.map { parameter in
            let type = parameter.type.flatMap { types.closure($0, in: initializer.visibility.file) }
            let isKeeping = parameter.isProperty || parameter.isVariadic
            let isSeen = parameter.fallback == nil || type?.isFunction == true
            return ClosureParameter(
                label: parameter.label,
                isOptional: parameter.isOptional,
                isVariadic: parameter.isVariadic,
                closure: isSeen ? (isKeeping ? type?.kept : type) : parameter.fallback
            )
        }
    }

    /// Whether `declared`, a class's initialisers, override each of its
    /// superclass's `designated` ones. As many must override one with the
    /// same labels as there are. A superclass with none has one without
    /// parameters.
    private func overridesAll(_ designated: [ClosureInitializer], among declared: [ClosureInitializer]) -> Bool {
        let overriding = declared.filter(\.isOverriding).reduce(into: [:]) { $0[$1.labels, default: 0] += 1 }
        return (designated.isEmpty ? [[]] : designated.map(\.labels))
            .reduce(into: [:]) { $0[$1, default: 0] += 1 }
            .allSatisfy { labels, count in (overriding[labels] ?? 0) >= count }
    }

    /// The designated initialisers of the class `scope`, those it inherits
    /// when it declares none; `seen` are its subclasses.
    private func designated(
        of scope: DeclarationScope,
        seen: Set<DeclarationScope> = []
    ) -> [ClosureInitializer] {
        let own = (initializers[scope] ?? []).filter(\.isDesignated)
        guard own.isEmpty, seen.contains(scope) == false else {
            return own
        }
        return scopes.superclass(of: scope).map { designated(of: $0, seen: seen.union([scope])) } ?? []
    }

    /// Whether the initialiser that `call`, in the file at `path` in the type
    /// it builds, means can only call the closure that its argument
    /// `argument` is, as each does that it could mean.
    func mustCall(_ argument: Syntax, of call: FunctionCallExprSyntax, in path: String) -> Bool {
        guard let file = files[path], let type = scopes.type(around: Syntax(call), in: file),
              let closure = ClosureArgument(argument, of: call) else {
            return false
        }
        let found = candidates(for: closure, building: type, from: file)
        return found.isEmpty == false && found.allSatisfy { $0.uses == [.called] }
    }
}

//
//  FunctionCollector+Records.swift
//  SwiftStatsCore
//
//  Key assembly, scope bookkeeping and the per-record measurements (range,
//  stripped lines, body hash, role).
//

import SwiftSyntax

extension FunctionCollector {
    /// The role of a non-`func` record: helper in a test target, production
    /// elsewhere. Only functions can be tests.
    var nonTestRole: CodeRole {
        context.isTestTarget ? .helper : .production
    }

    /// Whether the innermost scope is a record or context.
    var isInsideRecordScope: Bool {
        if case .record? = scopes.last {
            return true
        }
        return false
    }

    /// The access rules of the innermost type or extension body, or the
    /// file's when there is none.
    var enclosingAccess: AccessScope {
        for scope in scopes.reversed() {
            if case .type(let type) = scope {
                return type.members
            }
        }
        return .file
    }

    /// Opens a key context for a binding's initialiser, `node`. Its key isn't
    /// numbered, but the one noted is, as SwiftCodeMetrics numbers it.
    func pushInitializerContext(for binding: PatternBindingSyntax, node: Syntax) {
        let variable = Self.variable(of: binding)
        let declaration = DeclarationRenderer.initializerContext(binding, variable: variable)
        let isFileScoped = variable.map { Self.isFileScoped($0.modifiers) } ?? false
        let assembled = makeKey(declaration: declaration, isFileScoped: isFileScoped)
        contexts.append(KeyContext(key: numbered(assembled), node: node))
        pushContext(key: assembled.key, node: node)
    }

    /// Opens a key context for the attributes of a member variable, a global
    /// or a type; other declarations' attributes open none.
    func pushAttributeContext(for attributes: AttributeListSyntax) {
        guard let declaration = DeclarationRenderer.attributeContext(of: attributes) else {
            return
        }
        // A type's own scope is open already, and says whether it is file-scoped.
        let variable = attributes.parent?.as(VariableDeclSyntax.self)
        let isFileScoped = variable.map { Self.isFileScoped($0.modifiers) } ?? false
        pushNumberedContext(declaration: declaration, isFileScoped: isFileScoped, node: Syntax(attributes))
    }

    /// Opens and notes the key context `declaration`, which `node` is,
    /// numbered when it is nested and repeats, as SwiftCodeMetrics numbers it.
    func pushNumberedContext(declaration: String, isFileScoped: Bool, node: Syntax) {
        let key = numbered(makeKey(declaration: declaration, isFileScoped: isFileScoped))
        contexts.append(KeyContext(key: key, node: node))
        pushContext(key: key, node: node)
    }

    /// Reads what the file `node` declares `private`, and what caps the
    /// members of its extensions.
    func readTypes(of node: SourceFileSyntax) {
        fileScopedTypes = FileScopedTypes.paths(in: node)
        let module = C99Identifier.moduleName(of: context.module)
        fileScopedNames = FileScopedTypes.names(in: node, module: module)
        typeAccess = context.typeAccess ?? TypeAccessIndex(files: [(context.file, node)], module: module)
    }

    /// Notes the range of `node`, a freestanding macro, and skips it.
    func skipMacro(_ node: Syntax) -> SyntaxVisitorContinueKind {
        macroArguments.append(context.span(
            from: node.positionAfterSkippingLeadingTrivia,
            to: node.endPositionBeforeTrailingTrivia
        ))
        return .skipChildren
    }

    /// Opens a type scope.
    func pushType(name: String, modifiers: DeclModifierListSyntax, owner: SyntaxIdentifier) {
        let enclosing = enclosingAccess
        let access = enclosing.level(of: modifiers)
        scopes.append(.type(TypeScope(
            owner: owner,
            pathComponent: name,
            typeName: name,
            simpleName: name,
            isFileScoped: Self.isFileScoped(modifiers),
            members: enclosing.members(ofTypeAt: access, isAtFileScope: scopes.isEmpty)
        )))
    }

    /// Closes the innermost scope if `owner` opened it.
    func popScope(owner: SyntaxIdentifier) {
        if scopes.last?.owner == owner {
            scopes.removeLast()
        }
    }

    /// The role of a `func`: in a test target, a test if it is a Swift
    /// Testing `@Test` (including one inside an `#if` in its attribute list)
    /// or an XCTest `test…` method, otherwise a helper.
    func role(forFunction node: FunctionDeclSyntax) -> CodeRole {
        guard context.isTestTarget else {
            return .production
        }
        let isSwiftTesting = AttributeFacts.testAttribute(in: node.attributes) != nil
        return isSwiftTesting || isXCTestMethod(node) ? .test : .helper
    }

    /// Records an explicit accessor with code, of a property or a subscript.
    func addAccessor(_ node: AccessorDeclSyntax, body: CodeBlockSyntax) {
        let kind = node.accessorSpecifier.text
        let block = node.parent?.parent?.as(AccessorBlockSyntax.self)
        var owner = ""
        var name = "subscript"
        var isFileScoped = false
        if let binding = block?.parent?.as(PatternBindingSyntax.self) {
            let variable = Self.variable(of: binding)
            owner = DeclarationRenderer.property(binding, modifiers: variable?.modifiers)
            name = CanonicalText.render(binding.pattern)
            isFileScoped = variable.map { Self.isFileScoped($0.modifiers) } ?? false
        }
        addRecord(RecordDraft(
            kind: .accessor,
            name: name,
            accessorKind: kind,
            declaration: DeclarationRenderer.accessor(owner: owner, kind: kind),
            isFileScoped: isFileScoped,
            node: Syntax(node),
            countFrom: node.attributes.endPosition,
            bodyTokens: CanonicalText.tokenStream(body),
            body: Syntax(body),
            role: nonTestRole
        ))
    }

    /// Records the draft under the current scopes and opens its own scope.
    func addRecord(_ draft: RecordDraft) {
        let assembled = makeKey(declaration: draft.declaration, isFileScoped: draft.isFileScoped)
        let key = numbered(assembled)
        let parentKey = assembled.parentKey
        let lines = context.lineSet(of: draft.node, from: draft.countFrom)
        var record = FunctionRecord(
            key: key,
            module: context.module,
            kind: draft.kind,
            name: draft.name,
            accessorKind: draft.accessorKind,
            file: context.file,
            range: context.span(
                from: draft.node.positionAfterSkippingLeadingTrivia,
                to: draft.node.endPositionBeforeTrailingTrivia
            ),
            strippedLines: lines.count,
            bodyLines: context.innerLineCount(of: draft.body),
            parameterCount: DeclarationFacts.parameterCount(of: draft.node),
            isDocumented: DeclarationFacts.isDocumented(draft.node),
            isAsync: DeclarationFacts.isAsync(draft.node),
            bodyHash: BodyHash.of(text: draft.bodyTokens),
            parentKey: parentKey,
            ifConfig: conditions.isEmpty ? nil : Self.conjunction(conditions),
            role: draft.role,
            access: access(of: draft.node, isNested: assembled.isNested, parentKey: parentKey)
        )
        if Self.isSubscriptAccessor(draft.node), let parent = records.last(where: { $0.key == parentKey }) {
            // A subscript's accessors are its type's members, as it is.
            record.typePath = parent.typePath
            record.typeFile = parent.typeFile
        } else {
            record.typePath = assembled.typePath
            record.typeFile = assembled.isTypeFileScoped ? context.file : nil
        }
        noteShape(of: draft.node, record: record)
        records.append(record)
        scopes.append(.record(RecordScope(
            owner: draft.node.id,
            key: key,
            conditionDepth: conditions.count,
            isRecord: true
        )))
    }

    /// Notes what `node`, which opens `record`, matches requirements by
    /// (`MemberSelector`) and calls fit (`CallSignature`).
    private func noteShape(of node: Syntax, record: FunctionRecord) {
        if record.typePath != nil, let selector = MemberSelector.selector(of: node) {
            selectors[record.range.start] = selector
        }
        if let signature = CallSignature(of: node) {
            signatures[record.range.start] = signature
        }
    }

    /// Adds the file's synthetic top-level-code record when the file has
    /// top-level statements (PRD §6.1a), including those in every branch of a
    /// top-level `#if`. Declarations don't count: global variable initialisers
    /// attach to the file instead.
    func addTopLevelCode(_ file: SourceFileSyntax) {
        var statements: [CodeBlockItemSyntax] = []
        Self.collectStatements(file.statements, into: &statements)
        guard let first = statements.first, let last = statements.last else {
            return
        }
        var lines = Set<Int>()
        for statement in statements {
            lines.formUnion(context.lineSet(of: Syntax(statement), from: statement.position))
        }
        let key = makeKey(declaration: "<top-level code>", isFileScoped: true).key
        topLevelKey = key
        topLevelItems = Set(statements.map(\.id))
        records.append(FunctionRecord(
            key: key,
            module: context.module,
            kind: .topLevelCode,
            name: "<top-level>",
            accessorKind: nil,
            file: context.file,
            range: context.span(
                from: first.positionAfterSkippingLeadingTrivia,
                to: last.endPositionBeforeTrailingTrivia
            ),
            strippedLines: lines.count,
            bodyLines: lines.count,
            parameterCount: nil,
            isDocumented: false,
            isAsync: false,
            bodyHash: BodyHash.of(text: statements.map(CanonicalText.tokenStream).joined(separator: " ")),
            parentKey: nil,
            ifConfig: nil,
            role: nonTestRole,
            access: .internal
        ))
    }

    /// The access of the record `node` opens: `local` when `isNested`,
    /// except that a subscript's accessors take its level unless it is
    /// local itself; otherwise by the innermost type's rules.
    private func access(of node: Syntax, isNested: Bool, parentKey: String?) -> FunctionAccess {
        if Self.isSubscriptAccessor(node) {
            let parent = records.last { $0.key == parentKey }
            if parent?.access == .local {
                return .local
            }
        } else if isNested {
            return .local
        }
        return FunctionAccess(Self.accessLevel(of: node, in: enclosingAccess))
    }

    /// Opens the key context `key`, which `node` is.
    private func pushContext(key: String, node: Syntax) {
        scopes.append(.record(RecordScope(owner: node.id, key: key, conditionDepth: conditions.count, isRecord: false)))
    }

    /// Assembles a key from the open scopes (PRD §6.1). Inside a record or
    /// context its key is the prefix; otherwise the module is. `parentKey`
    /// is the innermost record's, past any context inside it.
    private func makeKey(declaration: String, isFileScoped: Bool) -> AssembledKey {
        var prefix: RecordScope?
        var parentKey: String?
        var typeScopes: [TypeScope] = []
        for scope in scopes {
            switch scope {
            case .record(let record):
                prefix = record
                parentKey = record.isRecord ? record.key : parentKey
                typeScopes = []

            case .type(let type):
                typeScopes.append(type)
            }
        }
        var key = prefix.map { $0.key + " / " } ?? context.module + "::"
        let path = typeScopes.map(\.pathComponent).joined(separator: ".")
        if path.isEmpty == false {
            key += path + "::"
        }
        key += declaration
        let localConditions = Array(conditions.dropFirst(prefix?.conditionDepth ?? 0))
        if localConditions.isEmpty == false {
            key += " #if " + Self.conjunction(localConditions)
        }
        if prefix == nil, isFileScoped || typeScopes.contains(where: \.isFileScoped) {
            key += " @ " + context.file
        }
        let typePath = prefix == nil && typeScopes.isEmpty == false
            ? typeScopes.map(\.typeName).joined(separator: ".")
            : nil
        return AssembledKey(
            key: key,
            parentKey: parentKey,
            isNested: prefix != nil,
            typePath: typePath,
            isTypeFileScoped: typePath.map { FileScopedTypes.isFileScoped($0, in: fileScopedTypes) } ?? false
        )
    }

    /// `assembled`'s key, numbered when it is nested and repeats: Swift
    /// allows local functions of the same name in sibling blocks
    /// (`if … { func f() } else { func f() }`).
    private func numbered(_ assembled: AssembledKey) -> String {
        guard assembled.isNested else {
            return assembled.key
        }
        let occurrence = nestedKeyCounts[assembled.key, default: 0] + 1
        nestedKeyCounts[assembled.key] = occurrence
        return occurrence > 1 ? assembled.key + " #\(occurrence)" : assembled.key
    }

    /// Whether `node` is an XCTest test method: an instance `func` named
    /// `test…` with no parameters, directly inside an `XCTestCase` subclass
    /// or an extension of one.
    private func isXCTestMethod(_ node: FunctionDeclSyntax) -> Bool {
        let returnType = node.signature.returnClause.map { CanonicalText.render($0.type) }
        guard node.name.text.hasPrefix("test"),
              node.signature.parameterClause.parameters.isEmpty,
              returnType == nil || returnType == "Void" || returnType == "()",
              DeclarationRenderer.typeLevelPrefix(node.modifiers).isEmpty,
              case .type(let owner)? = scopes.last else {
            return false
        }
        return context.testCaseClasses.contains(owner.simpleName)
    }
}

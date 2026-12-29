//
//  SiteClassifier.swift
//  coupling-probe
//
//  The checker's own reading of M7b design §5.3, with errata E6, E7, E10
//  and E18, over one parsed file. Step 1 finds the mention's token: the position,
//  with a byte order mark's 3 bytes taken off line 1's column, becomes a
//  tree offset, `token(at:)` names the token, and its name (backticks
//  stripped) must be the mention's, the name after `::` when the position is
//  a module selector's (`Core::Desk`); or, by E7, the token is the case name
//  of an enum case pattern whose base spells the mention, or, by E18, whose
//  base spells anything when the index files an enum case there. A case
//  written after a module selector (`Plain.Core::missing`) is filed at its
//  own name, and the type at the module. Then the first class that
//  applies: a qualifier (step 2: `A` in `A.B` in a type, or in
//  `A.B(…)` and `A.B.self` where the index files a package type or its
//  constructor at `B`; a chain's middle part by E6; not `A` in `A.init(…)`,
//  by E18), a signature (step 3: a
//  default value or an attribute's arguments), an attribute's name (E10's
//  step, between 3 and 4: `Boxed` and `Tag` in `@Boxed<Tag>`, `Inner` in
//  `@Space.Inner`), an extension head (step 4: the extended type's generic
//  arguments, or the extension's `where` clause), else plain.
//

import SwiftSyntax

/// Classifies the type mentions of one file.
struct SiteClassifier {
    /// The parsed file, without its byte order mark.
    let tree: SourceFileSyntax
    /// Whether the file starts with a byte order mark.
    let byteOrderMark: Bool
    /// Where the index files a package type, a constructor of one or a
    /// typealias.
    let qualifiers: Set<SitePosition>
    /// Where the index files an enum case.
    let cases: Set<SitePosition>
    /// The tree's lines.
    private let lines: LineTable

    /// A classifier over `tree`.
    init(tree: SourceFileSyntax, byteOrderMark: Bool, qualifiers: Set<SitePosition>, cases: Set<SitePosition>) {
        self.tree = tree
        self.byteOrderMark = byteOrderMark
        self.qualifiers = qualifiers
        self.cases = cases
        lines = LineTable(bytes: tree.syntaxTextBytes)
    }

    /// The name a token spells: an identifier's name without backticks,
    /// else its text.
    private static func spelled(_ token: TokenSyntax) -> String {
        token.identifier?.name ?? token.text
    }

    /// The name a module selector qualifies when `token` is the selector's
    /// module: the index files `Desk` of `Core::Desk` at `Core`.
    private static func afterSelector(_ token: TokenSyntax) -> TokenSyntax {
        guard isChild(token, at: \ModuleSelectorSyntax.moduleName),
              let colons = token.nextToken(viewMode: .sourceAccurate),
              let name = colons.nextToken(viewMode: .sourceAccurate) else {
            return token
        }
        return name
    }

    /// Whether `node` sits in its parent at `path`.
    private static func isChild(_ node: some SyntaxProtocol, at path: AnyKeyPath) -> Bool {
        node.keyPathInParent == path
    }

    /// Whether `token` is its parent reference's base name.
    private static func reference(named token: TokenSyntax) -> DeclReferenceExprSyntax? {
        guard let reference = token.parent?.as(DeclReferenceExprSyntax.self),
              reference.baseName.id == token.id else {
            return nil
        }
        return reference
    }

    /// The mention's class, or nil when §5.3 step 1 finds no token.
    func site(of mention: SiteMention) -> SiteClass? {
        guard let token = mentionToken(mention) else {
            return nil
        }
        if isQualifier(token) {
            return .qualifier
        }
        if isSignature(token) {
            return .signature
        }
        if isAttributeName(token) {
            return .attributeName
        }
        if isExtensionHead(token) {
            return .extensionHead
        }
        return .plain
    }

    /// Step 1, with errata E7 and E18.
    private func mentionToken(_ mention: SiteMention) -> TokenSyntax? {
        let shift = byteOrderMark && mention.line == 1 ? SourceFile.byteOrderMark.count : 0
        guard let offset = lines.offset(line: mention.line, column: mention.column - shift),
              let found = tree.token(at: AbsolutePosition(utf8Offset: offset)) else {
            return nil
        }
        let token = Self.afterSelector(found)
        if Self.spelled(token) == mention.name {
            return token
        }
        guard let base = patternBase(of: token) else {
            return nil
        }
        if cases.contains(place(of: token)) {
            return lastName(of: base)
        }
        return caseBase(base, named: mention.name)
    }

    /// The base of the member access inside an expression pattern whose
    /// member name is `token`.
    private func patternBase(of token: TokenSyntax) -> ExprSyntax? {
        guard let reference = Self.reference(named: token),
              let access = reference.parent?.as(MemberAccessExprSyntax.self),
              access.declName.id == reference.id,
              access.ancestorOrSelf(mapping: { $0.as(ExpressionPatternSyntax.self) }) != nil else {
            return nil
        }
        return access.base
    }

    /// Erratum E18: the last name of a pattern's base, `Boxed` in
    /// `Boxed<Int>` and `Away` in `Outer.Away`.
    private func lastName(of base: ExprSyntax) -> TokenSyntax? {
        if let specialization = base.as(GenericSpecializationExprSyntax.self) {
            return lastName(of: specialization.expression)
        }
        if let access = base.as(MemberAccessExprSyntax.self) {
            return access.declName.baseName
        }
        return base.as(DeclReferenceExprSyntax.self)?.baseName
    }

    /// Erratum E7: a pattern's base that is a reference, or a member access
    /// whose member, spells `name`: that base token.
    private func caseBase(_ base: ExprSyntax, named name: String) -> TokenSyntax? {
        if let baseReference = base.as(DeclReferenceExprSyntax.self), Self.spelled(baseReference.baseName) == name {
            return baseReference.baseName
        }
        if let baseAccess = base.as(MemberAccessExprSyntax.self), Self.spelled(baseAccess.declName.baseName) == name {
            return baseAccess.declName.baseName
        }
        return nil
    }

    /// Where the index files a symbol at `token`: its line and column, with
    /// a byte order mark's bytes on line 1.
    private func place(of token: TokenSyntax) -> SitePosition {
        let place = lines.position(ofOffset: token.positionAfterSkippingLeadingTrivia.utf8Offset)
        let shift = byteOrderMark && place.line == 1 ? SourceFile.byteOrderMark.count : 0
        return SitePosition(line: place.line, column: place.column + shift)
    }

    /// Step 2, with erratum E6, and E18's: the keyword `init` is no nested
    /// type's name. Nor is an enum case's (E7's correction), which is asked
    /// at the member's name: its first token may be a module selector's.
    private func isQualifier(_ token: TokenSyntax) -> Bool {
        if let identifierType = token.parent?.as(IdentifierTypeSyntax.self), identifierType.name.id == token.id {
            return Self.isChild(identifierType, at: \MemberTypeSyntax.baseType)
        }
        if let memberType = token.parent?.as(MemberTypeSyntax.self), memberType.name.id == token.id {
            return Self.isChild(memberType, at: \MemberTypeSyntax.baseType)
        }
        guard let reference = Self.reference(named: token) else {
            return false
        }
        var candidate = Syntax(reference)
        if let access = reference.parent?.as(MemberAccessExprSyntax.self), access.declName.id == reference.id {
            candidate = Syntax(access)
        }
        if let specialization = candidate.parent?.as(GenericSpecializationExprSyntax.self),
           Self.isChild(candidate, at: \GenericSpecializationExprSyntax.expression) {
            candidate = Syntax(specialization)
        }
        guard Self.isChild(candidate, at: \MemberAccessExprSyntax.base),
              let outer = candidate.parent?.as(MemberAccessExprSyntax.self) else {
            return false
        }
        if case .keyword(.`init`) = outer.declName.baseName.tokenKind {
            return false
        }
        guard cases.contains(place(of: outer.declName.baseName)) == false,
              let first = outer.declName.firstToken(viewMode: .sourceAccurate) else {
            return false
        }
        return qualifiers.contains(place(of: first))
    }

    /// Step 3: an ancestor is a function or enum case parameter's default
    /// value, or an attribute's arguments.
    private func isSignature(_ token: TokenSyntax) -> Bool {
        var node: Syntax? = Syntax(token)
        while let current = node {
            if Self.isChild(current, at: \FunctionParameterSyntax.defaultValue)
                || Self.isChild(current, at: \EnumCaseParameterSyntax.defaultValue)
                || Self.isChild(current, at: \AttributeSyntax.arguments) {
                return true
            }
            node = current.parent
        }
        return false
    }

    /// Erratum E10's step: an ancestor, the token's own type node included,
    /// is an attribute's name.
    private func isAttributeName(_ token: TokenSyntax) -> Bool {
        var node: Syntax? = Syntax(token)
        while let current = node {
            if Self.isChild(current, at: \AttributeSyntax.attributeName) {
                return true
            }
            node = current.parent
        }
        return false
    }

    /// Step 4: an ancestor is a generic argument clause inside an
    /// extension's extended type, or the extension's `where` clause.
    private func isExtensionHead(_ token: TokenSyntax) -> Bool {
        var node: Syntax? = Syntax(token)
        var insideArguments = false
        while let current = node {
            if current.is(GenericArgumentClauseSyntax.self) {
                insideArguments = true
            }
            if insideArguments, Self.isChild(current, at: \ExtensionDeclSyntax.extendedType) {
                return true
            }
            if Self.isChild(current, at: \ExtensionDeclSyntax.genericWhereClause) {
                return true
            }
            node = current.parent
        }
        return false
    }
}

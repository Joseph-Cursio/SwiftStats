//
//  ReferenceSite.swift
//  SwiftStatsCore
//
//  Where an explicit type mention sits (M7b, design §5.3), decided from
//  SwiftStats' own parse while the index is read. The mention's (line,
//  column), which counts a byte order mark's bytes on line 1 as SwiftStats
//  does, becomes a tree position through `TreeOffsets` (§3.9), and the
//  token there must spell the mention's name (backticks aside). For a name
//  written after a module selector (`Core::Desk`) the index gives the
//  selector's position, so the token is the one after `::`. Otherwise the
//  token isn't found, unless it is an enum case pattern's case name
//  after a base spelling the mention's name, where the index files the
//  written type a second time (erratum E7), or, when a case is filed there
//  too, after any base (`catch Boxed<Int>.missing`, or a typealias's name,
//  erratum E18): the base's last name is then the token. After a module
//  selector (`catch Plain.Core::missing`) the type is filed at `Core` and
//  the case at `missing`.
//  The first class that applies, in this order:
//  a qualifier, when the token names an `IdentifierTypeSyntax` that is the
//  base type of a `MemberTypeSyntax` (`A.B` in a type), or a
//  `DeclReferenceExprSyntax`, possibly specialized
//  (`GenericSpecializationExprSyntax`), that is the base of a
//  `MemberAccessExprSyntax` whose member name has, in the same file at its
//  position, an occurrence of a package type, of a constructor of one, or
//  of a typealias (`A.B(…)`, `A.B.self`; not `A.f()` or `A.shared`, nor
//  `A.missing` in an enum case pattern, where a case is filed beside the
//  type, nor `A.init(…)`; erratum E18), and likewise for a chain's middle
//  part (`B` in `A.B.C`, erratum E6); a signature, under a function or
//  enum case parameter's default value or an attribute's arguments; an
//  attribute's name, under the name of an attribute, its
//  generic arguments included (`@Lines`, `@Boxed<Tag>`); an extension head,
//  under the generic arguments of an extension's extended type or in its
//  `where` clause (the extended type's own name is its `extendedBy`
//  container, never a counted mention); plain otherwise.
//

import SwiftSyntax

/// The site class of an explicit type mention.
enum ReferenceSite: CaseIterable, Sendable {
    /// In an attribute's name, or the name's generic arguments.
    case attributeName
    /// Among an extension's extended type's generic arguments, or in its
    /// `where` clause.
    case extensionHead
    /// Any other site.
    case plain
    /// Qualifying a nested type.
    case qualifier
    /// In a parameter's default value or an attribute's arguments.
    case signature

    /// Classes type mentions in the scan's parsed files.
    struct Classifier {
        /// The parsed files, by path.
        private let files: [String: ParsedFile]
        /// Their tree offsets.
        private let offsets: TreeOffsets
        /// Each file's occurrences, by path, as the join files them.
        private let occurrences: [String: [IndexOccurrenceFact]]
        /// Whether an occurrence's symbol is a package type or a
        /// constructor of one.
        private let namesPackageType: (IndexOccurrenceFact) -> Bool
        /// Each file's occurrences by position, made once per file when a
        /// place is first looked up in it.
        private var byPosition: [String: [SourcePosition: [IndexOccurrenceFact]]] = [:]

        /// A classifier over `parsed` (by path), member names looked up
        /// among `occurrences` (by path), `namesPackageType` saying whether
        /// an occurrence's symbol is a package type or a constructor of one.
        init(
            parsed: [String: ParsedFile],
            occurrences: [String: [IndexOccurrenceFact]],
            namesPackageType: @escaping (IndexOccurrenceFact) -> Bool
        ) {
            files = parsed
            offsets = TreeOffsets(Array(parsed.values))
            self.occurrences = occurrences
            self.namesPackageType = namesPackageType
        }

        /// The token that `token`, found at an occurrence's position,
        /// stands for: the name after `::` when `token` is a module
        /// selector's module (`Desk` in `Core::Desk`, where the index files
        /// `Desk` at `Core`), else `token`.
        private static func selected(_ token: TokenSyntax) -> TokenSyntax {
            guard let selector = token.parent?.as(ModuleSelectorSyntax.self), selector.moduleName.id == token.id else {
                return token
            }
            return selector.colonColon.nextToken(viewMode: .sourceAccurate) ?? token
        }

        /// The token of the mention named `name` found at `token`: `token`
        /// when it spells `name` (backticks aside). Else, when `token` is
        /// the member name of a member access inside an expression pattern
        /// and the access's base ends in a token spelling `name`, that base
        /// token: the index files an enum case pattern's written type a
        /// second time at the case name (`catch Failure.missing`, design
        /// §5.3, erratum E7). When an enum case is filed at the member name
        /// too (`isCase`), the base's last name whatever it spells, read
        /// through its generic arguments: `Boxed` in `Boxed<Int>.missing`,
        /// or a typealias of the type (erratum E18). Else nil.
        private static func mentionToken(_ token: TokenSyntax, named name: String, isCase: Bool) -> TokenSyntax? {
            if spelling(token) == name {
                return token
            }
            guard let member = token.parent?.as(DeclReferenceExprSyntax.self), member.baseName.id == token.id,
                  let access = member.parent?.as(MemberAccessExprSyntax.self), access.declName.id == member.id,
                  access.ancestorOrSelf(mapping: { $0.as(ExpressionPatternSyntax.self) }) != nil else {
                return nil
            }
            let specialized = isCase ? access.base?.as(GenericSpecializationExprSyntax.self) : nil
            let written = specialized?.expression ?? access.base
            let base = written?.as(DeclReferenceExprSyntax.self)?.baseName
                ?? written?.as(MemberAccessExprSyntax.self)?.declName.baseName
            guard let base, isCase || spelling(base) == name else {
                return nil
            }
            return base
        }

        /// The name `token` spells: an identifier's name without
        /// backticks, else its text.
        private static func spelling(_ token: TokenSyntax) -> String {
            token.identifier?.name ?? token.text
        }

        /// Whether `token` lies under a function or enum case parameter's
        /// default value, or an attribute's arguments.
        private static func isSignature(_ token: TokenSyntax) -> Bool {
            var node = Syntax(token)
            while let parent = node.parent {
                if node.is(InitializerClauseSyntax.self),
                   parent.as(FunctionParameterSyntax.self)?.defaultValue?.id == node.id
                    || parent.as(EnumCaseParameterSyntax.self)?.defaultValue?.id == node.id {
                    return true
                }
                if let attribute = parent.as(AttributeSyntax.self), let arguments = attribute.arguments,
                   Syntax(arguments).id == node.id {
                    return true
                }
                node = parent
            }
            return false
        }

        /// Whether `token` lies under an attribute's name, its generic
        /// arguments included.
        private static func isAttributeName(_ token: TokenSyntax) -> Bool {
            var node = Syntax(token)
            while let parent = node.parent {
                if parent.as(AttributeSyntax.self)?.attributeName.id == node.id {
                    return true
                }
                node = parent
            }
            return false
        }

        /// Whether `token` lies under the generic arguments of an
        /// extension's extended type, or in the extension's `where`
        /// clause.
        private static func isExtensionHead(_ token: TokenSyntax) -> Bool {
            var node = Syntax(token)
            var underGenericArguments = false
            while let parent = node.parent {
                if node.is(GenericArgumentClauseSyntax.self) {
                    underGenericArguments = true
                }
                if let extended = parent.as(ExtensionDeclSyntax.self) {
                    return underGenericArguments && extended.extendedType.id == node.id
                        || extended.genericWhereClause?.id == node.id
                }
                node = parent
            }
            return false
        }

        /// The site class of the type mention `located`; nil when its file
        /// wasn't parsed, its position lies outside the parsed text, or the
        /// token there is neither its name nor the case name of an enum case
        /// pattern whose base stands for it (`mentionToken`).
        mutating func site(of located: OccurrenceFacts.Located) -> ReferenceSite? {
            let occurrence = located.occurrence
            let position = SourcePosition(line: occurrence.line, column: occurrence.column)
            guard let file = files[located.file],
                  let offset = offsets.offset(of: position, in: located.file),
                  offset >= 0,
                  let found = file.tree.token(at: AbsolutePosition(utf8Offset: offset)) else {
                return nil
            }
            let written = Self.selected(found)
            let isCase = namesCase(written, in: located.file)
            guard let token = Self.mentionToken(written, named: occurrence.name, isCase: isCase) else {
                return nil
            }
            if isQualifier(token, in: located.file) {
                return .qualifier
            }
            if Self.isSignature(token) {
                return .signature
            }
            if Self.isAttributeName(token) {
                return .attributeName
            }
            if Self.isExtensionHead(token) {
                return .extensionHead
            }
            return .plain
        }

        /// Whether `token`, in `file`, qualifies a nested type: the name of
        /// a member type's base type, or the base of a member access whose
        /// member is a package type, a constructor of one, or a typealias,
        /// whatever it stands for (erratum E18). A member place that holds
        /// an enum case names a case: an enum case pattern's written type
        /// is filed there again (erratum E7). A member written with the
        /// keyword `init` names no type (erratum E18), though a constructor
        /// is filed there. A chain's middle part (`B` in `A.B.C`) qualifies
        /// too: the name of a member type that is itself a member type's
        /// base type, or the member of an access that is itself such a base
        /// (design §5.3, erratum E6).
        private mutating func isQualifier(_ token: TokenSyntax, in file: String) -> Bool {
            if let named = token.parent?.as(IdentifierTypeSyntax.self), named.name.id == token.id {
                return named.parent?.as(MemberTypeSyntax.self)?.baseType.id == named.id
            }
            if let member = token.parent?.as(MemberTypeSyntax.self), member.name.id == token.id {
                return member.parent?.as(MemberTypeSyntax.self)?.baseType.id == member.id
            }
            guard let reference = token.parent?.as(DeclReferenceExprSyntax.self),
                  reference.baseName.id == token.id else {
                return false
            }
            var base = Syntax(reference)
            if let middle = base.parent?.as(MemberAccessExprSyntax.self), middle.declName.id == reference.id {
                base = Syntax(middle)
            }
            if let specialized = base.parent?.as(GenericSpecializationExprSyntax.self),
               specialized.expression.id == base.id {
                base = Syntax(specialized)
            }
            guard let access = base.parent?.as(MemberAccessExprSyntax.self), access.base?.id == base.id,
                  access.declName.baseName.tokenKind != .keyword(.`init`) else {
                return false
            }
            // The member's start, its module selector's when it has one:
            // where the index files it.
            guard let position = offsets.position(
                ofOffset: access.declName.positionAfterSkippingLeadingTrivia.utf8Offset,
                in: file
            ) else {
                return false
            }
            let filed = occurrences(in: file, at: position)
            return namesCase(access.declName.baseName, in: file) == false && filed.contains { occurrence in
                occurrence.kind == IndexSymbolKind.typealias || namesPackageType(occurrence)
            }
        }

        /// Whether the index files an enum case at `token`, a name in
        /// `file`. It files a case at the case's own name, also after a
        /// module selector, whose module is where it files a type
        /// (`Plain.Core::missing`).
        private mutating func namesCase(_ token: TokenSyntax, in file: String) -> Bool {
            let start = token.positionAfterSkippingLeadingTrivia.utf8Offset
            guard let position = offsets.position(ofOffset: start, in: file) else {
                return false
            }
            return occurrences(in: file, at: position).contains { $0.kind == IndexSymbolKind.enumConstant }
        }

        /// The occurrences in `file` at `position`.
        private mutating func occurrences(in file: String, at position: SourcePosition) -> [IndexOccurrenceFact] {
            if byPosition[file] == nil {
                byPosition[file] = Dictionary(grouping: occurrences[file, default: []]) { occurrence in
                    SourcePosition(line: occurrence.line, column: occurrence.column)
                }
            }
            return byPosition[file]?[position] ?? []
        }
    }

    /// The site class's bit in a `typeEdge` mask; a plain mention has one of
    /// its own in an extension of the owner declared in another target
    /// (`isForeign`), so that it can't be taken for one at home.
    func bit(isForeign: Bool) -> TypeEdgeMask {
        switch self {
        case .attributeName:
            .siteAttributeName

        case .extensionHead:
            .siteExtensionHead

        case .plain:
            isForeign ? .siteForeignPlain : .sitePlain

        case .qualifier:
            .siteQualifier

        case .signature:
            .siteSignature
        }
    }
}

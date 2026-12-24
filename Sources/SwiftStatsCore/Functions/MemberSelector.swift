//
//  MemberSelector.swift
//  SwiftStatsCore
//
//  What a type's member record is, in the form protocol requirements are
//  matched in (M5, tests per public function): `[static ]name(label:…)`
//  for a function (`_` for a parameter with no label), `[static ]op` for an
//  operator, whose labels Swift ignores, `[static ]name` for a property's
//  accessors and `subscript(label:…)` for a subscript and its accessors.
//  `Codable`'s two members have common labels, so they are told from
//  their overloads by the parameter's type: `init(from: Decoder)` and
//  `encode(to: Encoder)`. No other initialiser, and no deinitialiser,
//  witnesses a requirement the link rule knows, so they get none.
//

import SwiftSyntax

/// Selectors of member records.
enum MemberSelector {
    /// The type of the one parameter of each of `Codable`'s members.
    private static let coders = ["Decoder", "Encoder"]

    /// The selector of the record `node` opens; nil for a deinitialiser,
    /// top-level code, or an initialiser that isn't `Decodable`'s.
    static func selector(of node: Syntax) -> String? {
        if let initializer = node.as(InitializerDeclSyntax.self) {
            return coding(initializer.signature).map { "init(" + $0 + ")" }
        }
        if let function = node.as(FunctionDeclSyntax.self) {
            let head = DeclarationRenderer.typeLevelPrefix(function.modifiers) + function.name.text
            if DeclarationRenderer.isOperator(function) == false {
                if let parameter = coding(function.signature) {
                    return head + "(" + parameter + ")"
                }
                let labels = function.signature.parameterClause.parameters.map { $0.firstName.text + ":" }
                return head + "(" + labels.joined() + ")"
            }
            return head
        }
        if let subscriptDecl = node.as(SubscriptDeclSyntax.self) {
            return selector(of: subscriptDecl)
        }
        if let block = node.as(AccessorBlockSyntax.self) {
            return block.parent?.as(PatternBindingSyntax.self).map(selector(of:))
        }
        guard let owner = node.as(AccessorDeclSyntax.self)?.parent?.parent?.parent else {
            return nil
        }
        if let subscriptDecl = owner.as(SubscriptDeclSyntax.self) {
            return selector(of: subscriptDecl)
        }
        return owner.as(PatternBindingSyntax.self).map(selector(of:))
    }

    /// The parameter of `signature` as `label: Decoder` or `label: Encoder`,
    /// when it is the only one and of that type, however it is spelled
    /// (`any Decoder`, `Swift.Decoder`); nil otherwise.
    private static func coding(_ signature: FunctionSignatureSyntax) -> String? {
        let parameters = signature.parameterClause.parameters
        guard let label = parameters.first?.firstName.text,
              let coder = coders.first(where: { LawWitnesses.isCoder(parameters, named: $0) }) else {
            return nil
        }
        return label + ": " + coder
    }

    /// `[static ]subscript(label:…)`: a subscript parameter has an external
    /// label only when it is written with two names.
    private static func selector(of node: SubscriptDeclSyntax) -> String {
        let labels = node.parameterClause.parameters.map { parameter in
            (parameter.secondName == nil ? "_" : parameter.firstName.text) + ":"
        }
        return DeclarationRenderer.typeLevelPrefix(node.modifiers) + "subscript(" + labels.joined() + ")"
    }

    /// `[static ]name`, for a property's accessors.
    private static func selector(of binding: PatternBindingSyntax) -> String {
        let modifiers = FunctionCollector.variable(of: binding)?.modifiers
        return (modifiers.map(DeclarationRenderer.typeLevelPrefix) ?? "") + CanonicalText.render(binding.pattern)
    }
}

//
//  TestProperty.swift
//  SwiftStatsCore
//
//  A property of a test target, stored or computed, global or a type's, as
//  the property tests that read it see it (PRD §7.11): the names its
//  declaration writes, which tell the types of the values a test takes from
//  it, and what the functions it holds write (`HeldFunctionScan`). A
//  `private` or `fileprivate` one, or one in such a type, is read only in
//  its file.
//

import SwiftSyntax

/// A test target's property.
struct TestProperty {
    /// Its file.
    let file: String
    /// The names, without backticks, of the types and extensions around it,
    /// outermost first; empty at top level.
    let typePath: [String]
    /// Its name, without backticks.
    let name: String
    /// Whether only its file sees it.
    let isFileScoped: Bool
    /// What the functions it holds write, with every name the declaration
    /// writes among the paths.
    let references: TestReferences

    /// The properties `variable`, in the file at `path`, declares.
    static func properties(in variable: VariableDeclSyntax, path: String) -> [Self] {
        var types: [String] = []
        var isScoped = keepsToFile(variable.modifiers)
        var current = Syntax(variable).parent
        while let next = current {
            if let group = next.asProtocol(DeclGroupSyntax.self) {
                isScoped = isScoped || keepsToFile(group.modifiers)
                if let extended = group.as(ExtensionDeclSyntax.self) {
                    types = CallReferenceBuilder.path(of: extended.extendedType) + types
                } else if let named = next.asProtocol(NamedDeclSyntax.self) {
                    types.insert(CallSignature.name(of: named.name), at: 0)
                }
            }
            current = next.parent
        }
        return variable.bindings.compactMap { binding in
            guard let pattern = binding.pattern.as(IdentifierPatternSyntax.self) else {
                return nil
            }
            let written = TestBodyScan(viewMode: .sourceAccurate)
            written.walk(binding)
            return Self(
                file: path,
                typePath: types,
                name: CallSignature.name(of: pattern.identifier),
                isFileScoped: isScoped,
                references: HeldFunctionScan(binding).references.union(.naming(written.paths))
            )
        }
    }

    /// Whether `modifiers` keep a declaration to its file.
    private static func keepsToFile(_ modifiers: DeclModifierListSyntax) -> Bool {
        modifiers.contains { modifier in
            modifier.detail == nil && [.keyword(.private), .keyword(.fileprivate)].contains(modifier.name.tokenKind)
        }
    }
}

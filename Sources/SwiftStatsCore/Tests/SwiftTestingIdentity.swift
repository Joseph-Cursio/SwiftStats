//
//  SwiftTestingIdentity.swift
//  SwiftStatsCore
//
//  What Swift Testing matches a `--skip` regex against for one test (M5,
//  `TestSkipFilter`), beyond its name and type: where its `@Test`
//  attribute's name starts, which Swift Testing takes as the test's source
//  location (the `Test` after the `@`), and its labels, whose backticks a
//  signature doesn't keep. Also, for a test target, the path of each type
//  declared `@Suite`.
//
//  Swift Testing matches the ID of each `@Suite` type a test's ID passes
//  through, `<module>.<suite types…>`, skipping every test under one that
//  matches. A type without `@Suite` is a suite Swift Testing synthesises
//  only after filtering, so its ID is never matched. A type's path is the
//  names of the types around it and its own, an extension's written type
//  included (`extension A.B { @Suite struct C {} }` declares `A.B.C`).
//
//  Tags aren't read: Xcode 27.2's Testing library reads a `--skip tag:`
//  regex as a plain ID regex (`TestSkipFilter`).
//

import SwiftSyntax

/// What Swift Testing's `--skip` matches for one test.
struct SwiftTestingIdentity: Equatable, Sendable {
    /// The line of the `@Test` attribute's name.
    let line: Int
    /// The column of the `@Test` attribute's name.
    let column: Int
    /// The function's labels as the `@Test` macro writes them: in backticks
    /// when they are written so and can't follow a `.` bare
    /// (`` `init` ``, `` `two words` ``), bare otherwise (`init`, `_`, and
    /// `default` for `` `default` ``).
    let labels: [String]

    /// The identity of `function`, whose nodes' line and column `location`
    /// gives; nil when it has no `@Test` attribute.
    init?(_ function: FunctionDeclSyntax, location: (Syntax) -> (line: Int, column: Int)) {
        guard let test = AttributeFacts.testAttribute(in: function.attributes) else {
            return nil
        }
        let place = location(Syntax(test.attributeName))
        line = place.line
        column = place.column
        labels = function.signature.parameterClause.parameters.map { Self.written($0.firstName) }
    }

    /// `label` as the `@Test` macro writes it.
    private static func written(_ label: TokenSyntax) -> String {
        let bare = TestReferences.unescaped(label.text)
        return bare == label.text ? bare : TestSkipFilter.writtenFunction(bare)
    }

    /// The path of the type `node` declares, when it is a struct, class,
    /// enum or actor declared `@Suite`; empty otherwise, since a type's
    /// path holds at least its own name.
    static func suitePath(_ node: Syntax) -> [String] {
        guard let attributed = node.asProtocol((any WithAttributesSyntax).self),
              node.is(StructDeclSyntax.self) || node.is(ClassDeclSyntax.self)
                || node.is(EnumDeclSyntax.self) || node.is(ActorDeclSyntax.self),
              hasSuiteAttribute(attributed.attributes) else {
            return []
        }
        var path: [String] = []
        var current: Syntax? = node
        while let declaration = current {
            path.insert(contentsOf: components(of: declaration), at: 0)
            current = declaration.parent
        }
        return path
    }

    /// The names `node` adds to the path of the declarations in it: a
    /// type's name, an extension's written type; none for anything else.
    private static func components(of node: Syntax) -> [String] {
        if let extended = node.as(ExtensionDeclSyntax.self) {
            return CallReferenceBuilder.path(of: extended.extendedType)
        }
        guard node.is(StructDeclSyntax.self) || node.is(ClassDeclSyntax.self)
                || node.is(EnumDeclSyntax.self) || node.is(ActorDeclSyntax.self),
              let named = node.asProtocol((any NamedDeclSyntax).self) else {
            return []
        }
        return [CallSignature.name(of: named.name)]
    }

    /// Whether `list` holds a `@Suite` attribute.
    private static func hasSuiteAttribute(_ list: AttributeListSyntax) -> Bool {
        AttributeFacts.attributes(in: list).contains { attribute in
            let name = CanonicalText.render(attribute.attributeName)
            return name == "Suite" || name == "Testing.Suite"
        }
    }
}

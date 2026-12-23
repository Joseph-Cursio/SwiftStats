//
//  HeldFunctionScan.swift
//  SwiftStatsCore
//
//  What the functions a test target's property holds write (PRD §7.11).
//  Tests keep the implementations a law must hold for in a table outside
//  their body (`[("bare", { Names.bare($0) }), ("stripped",
//  Names.stripped)]`). A function counts where it is held as a value: the
//  initial value itself, or what a getter returns, and in it an element of
//  an array, a dictionary or a tuple, an argument of an initialiser or an
//  enum case (`Case(run: Names.bare)`), a branch of a conditional, or an
//  operand of `+` or `??`. What builds the property's other values is left
//  out, since it is input, not what is tested: a closure called on the spot
//  (`{ … }()`), one passed to a method (`Gen.int().map { … }`) or to a
//  generator's initialiser, and what a member is read from. A function
//  named without a call is only a name here, not a read of a member.
//

import SwiftSyntax

/// Finds the functions a property holds as values.
struct HeldFunctionScan {
    /// The operators whose operands a value may be.
    private static let choices: Set<String> = ["+", "??"]

    /// What the closures held write.
    private let closures = TestBodyScan(viewMode: .sourceAccurate)
    /// The names held.
    private let names = TestBodyScan(viewMode: .sourceAccurate)

    /// What the functions held write.
    var references: TestReferences {
        closures.references.union(TestReferences(
            paths: names.paths,
            members: [],
            calls: names.calls,
            operators: [],
            values: names.values,
            locals: []
        ))
    }

    /// The functions `binding` holds; none where its type is written and is
    /// a generator (`let texts: Gen<String> = .compose { … }`).
    init(_ binding: PatternBindingSyntax) {
        let type = binding.typeAnnotation.flatMap { CallReferenceBuilder.path(of: $0.type).last }
        guard type.map(Self.isGenerator) != true else {
            return
        }
        if let initial = binding.initializer {
            hold(initial.value)
        }
        switch binding.accessorBlock?.accessors {
        case .getter(let statements):
            hold(returnedBy: statements)

        case .accessors(let accessors):
            for accessor in accessors where accessor.accessorSpecifier.tokenKind == .keyword(.get) {
                accessor.body.map { hold(returnedBy: $0.statements) }
            }

        case nil:
            break
        }
    }

    /// Whether the type called `name` is a generator of inputs.
    private static func isGenerator(_ name: String) -> Bool {
        name == "Gen" || name.hasSuffix("Generator")
    }

    /// Whether a call of `callee` keeps the functions it is given: an
    /// initialiser of anything but a generator, or an implicit member, an
    /// enum's case.
    private static func keepsArguments(_ callee: ExprSyntax) -> Bool {
        if let member = callee.as(MemberAccessExprSyntax.self), member.base == nil {
            return true
        }
        var path = CallReferenceBuilder.path(of: callee)
        if let member = callee.as(MemberAccessExprSyntax.self),
           member.declName.baseName.tokenKind == .keyword(.`init`), let base = member.base {
            path = CallReferenceBuilder.path(of: base)
        }
        guard let name = path.last, name.first?.isUppercase == true else {
            return false
        }
        return isGenerator(name) == false
    }

    /// Takes the functions `expression` holds as a value.
    private func hold(_ expression: ExprSyntax) {
        if let closure = expression.as(ClosureExprSyntax.self) {
            closures.walk(closure)
        } else if let array = expression.as(ArrayExprSyntax.self) {
            array.elements.forEach { hold($0.expression) }
        } else if let dictionary = expression.as(DictionaryExprSyntax.self) {
            dictionary.content.as(DictionaryElementListSyntax.self)?.forEach { hold($0.value) }
        } else if let tuple = expression.as(TupleExprSyntax.self) {
            tuple.elements.forEach { hold($0.expression) }
        } else if let call = expression.as(FunctionCallExprSyntax.self) {
            hold(argumentsOf: call)
        } else if let member = expression.as(MemberAccessExprSyntax.self) {
            _ = names.visit(member)
        } else if let name = expression.as(DeclReferenceExprSyntax.self) {
            _ = names.visit(name)
        } else {
            hold(partsOf: expression)
        }
    }

    /// Takes the functions `call` is given, when it keeps them.
    private func hold(argumentsOf call: FunctionCallExprSyntax) {
        guard Self.keepsArguments(call.calledExpression) else {
            return
        }
        call.arguments.forEach { hold($0.expression) }
        call.trailingClosure.map { hold(ExprSyntax($0)) }
        call.additionalTrailingClosures.forEach { hold(ExprSyntax($0.closure)) }
    }

    /// Takes the functions the parts of `expression` that can be its value
    /// hold.
    private func hold(partsOf expression: ExprSyntax) {
        if let attempt = expression.as(TryExprSyntax.self) {
            hold(attempt.expression)
        } else if let sequence = expression.as(SequenceExprSyntax.self) {
            hold(operandsOf: sequence)
        } else if let choice = expression.as(IfExprSyntax.self) {
            hold(returnedBy: choice.body.statements)
            switch choice.elseBody {
            case .codeBlock(let block):
                hold(returnedBy: block.statements)

            case .ifExpr(let next):
                hold(ExprSyntax(next))

            case nil:
                break
            }
        } else if let choice = expression.as(SwitchExprSyntax.self) {
            for item in choice.cases {
                item.as(SwitchCaseSyntax.self).map { hold(returnedBy: $0.statements) }
            }
        }
    }

    /// Takes the functions the branches of each `? :` in `sequence` hold,
    /// and its operands, or those after its last `:`, when it joins or
    /// chooses between values.
    private func hold(operandsOf sequence: SequenceExprSyntax) {
        var operands: [ExprSyntax] = []
        for element in sequence.elements {
            if let choice = element.as(UnresolvedTernaryExprSyntax.self) {
                hold(choice.thenExpression)
                operands = []
            } else {
                operands.append(element)
            }
        }
        let operators = operands.compactMap { $0.as(BinaryOperatorExprSyntax.self)?.operator.text }
        if operators.allSatisfy(Self.choices.contains) {
            operands.forEach { hold($0) }
        }
    }

    /// Takes the functions `statements` return: what each `return` among
    /// them gives, and the value of the only expression there is.
    private func hold(returnedBy statements: CodeBlockItemListSyntax) {
        for statement in statements {
            switch statement.item {
            case .expr(let expression):
                let isChoice = expression.is(IfExprSyntax.self) || expression.is(SwitchExprSyntax.self)
                if statements.count == 1 || isChoice {
                    hold(expression)
                }

            case .stmt(let statement):
                if let result = statement.as(ReturnStmtSyntax.self)?.expression {
                    hold(result)
                } else if let choice = statement.as(ExpressionStmtSyntax.self) {
                    hold(choice.expression)
                }

            case .decl:
                break
            }
        }
    }
}

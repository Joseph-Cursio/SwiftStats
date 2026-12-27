import SwiftParser
@testable import SwiftStatsCore
import SwiftSyntax
import Testing

/// Which parameter of an initialiser a closure in a call goes to, as Swift
/// 6.4 gives it: each row was compiled and run (issue 146).
@Suite("Closure arguments")
struct ClosureArgumentTests {
    /// What the initialiser with `parameters` can do with the first closure
    /// of `call`: each parameter is its label, then `=` when a call may leave
    /// it out, then `...` when it takes any number, then `K` for a closure it
    /// keeps, `C` for one it calls or nothing for no closure, after how many
    /// inputs that has, unless none. What it can do is written so too, in
    /// that order.
    private static func uses(_ call: String, _ parameters: String) throws -> String {
        let statement = try #require(Parser.parse(source: call).statements.first?.item)
        let node = try #require(statement.as(FunctionCallExprSyntax.self))
        let plain = node.arguments.first { $0.expression.is(ClosureExprSyntax.self) }
        let first = try #require(plain.map(Syntax.init) ?? node.trailingClosure.map(Syntax.init))
        let read = parameters.split(separator: " ").map { written in
            let label = String(written.prefix { $0.isLowercase || $0 == "_" })
            let sample = written.contains("1") ? "{ $0 }" : (written.contains("2") ? "{ $1 }" : "{ }")
            let closure = Parser.parse(source: sample).statements.first?.item.as(ClosureExprSyntax.self)
            let use: ClosureUse? = written.hasSuffix("K") ? .kept : (written.hasSuffix("C") ? .called : nil)
            return ClosureParameter(
                label: label == "_" ? nil : label,
                isOptional: written.contains("=") || written.contains("..."),
                isVariadic: written.contains("..."),
                closure: use.map { ClosureType(use: $0, inputs: closure.map(ClosureInputs.init)) }
            )
        }
        let uses = try #require(ClosureArgument(first, of: node)).uses(for: read)
        return (uses.contains(.kept) ? "K" : "") + (uses.contains(.called) ? "C" : "")
    }

    @Test("a first trailing closure goes to the next parameter that takes one and is needed", arguments: [
        ("B { 1 }", "a= bC", "C"),
        ("B { 1 }", "a=K bC", "C"),
        ("B(b: 2) { 1 }", "a=K b c=C", "C"),
        ("B { 1 } c: { 2 }", "a=K bC cK", "C"),
        ("B { 1 } b: { 2 }", "a=C bK", "C"),
        ("B { 1 } b: { 2 }", "a=C x=K bK", "C"),
        ("B(1, 2) { 1 }", "_... bC", "C"),
        ("B(a: 1, 2, b: 3, 4) { 1 }", "a... b... cC", "C"),
        ("B(c: 2) { 1 }", "b=K c= d=C", "C"),
        ("B(a: 1) { 1 }", "a _C _=K", "C"),
        ("B { 1 } b: { 2 } _: { 3 }", "aC b...K", "C"),
        ("B { 1 }", "a...K", "K"),
        ("B { 1 }", "a...K bC", "C"),
        ("B(a: { 1 }) { 2 }", "a...K", "K"),
        ("B(a: { 1 }) { 2 }", "a...K n=", "K"),
        ("B(a: { 1 }) { 2 }", "a...K bC", "K"),
        ("B({ 1 }, b: { 2 }) { 3 }", "_C b...K", "C")
    ])
    func trailing(call: String, parameters: String, uses: String) throws {
        #expect(try Self.uses(call, parameters) == uses)
    }

    @Test("when it may go to one of two, Swift 5 takes the last and Swift 6 the first")
    func modes() throws {
        #expect(try Self.uses("B { 1 }", "a=K b=C") == "KC")
        #expect(try Self.uses("B { 1 }", "a=C n= b=K") == "KC")
        #expect(try Self.uses("B { 1 }", "a=C b=C") == "C")
    }

    @Test("a call that doesn't fit an initialiser isn't of it", arguments: [
        ("B { 1 }", "aC bK"),
        ("B { 1 }", "a"),
        ("B { 1 }", "a bC"),
        ("B { 1 }", ""),
        ("B { 1 } _: { 2 }", "_C bC"),
        ("B { 1 } n: { 2 }", "a=C"),
        ("B(c: 1, a: 1) { 1 }", "a= c= bC"),
        ("B(b: { 1 })", "aC"),
        ("B(b: { 1 })", "_C"),
        ("B({ 1 })", "bC"),
        ("B(b: { 1 }, c: 2)", "bC"),
        ("B(b: { 1 })", "bC c")
    ])
    func other(call: String, parameters: String) throws {
        #expect(try Self.uses(call, parameters).isEmpty)
    }

    @Test("a parameter takes no closure with another number of inputs", arguments: [
        ("B { 1 }", "a1=K b=C", "C"),
        ("B { $0 }", "a=K b1=C", "C"),
        ("B { x, _ in x }", "a=K b=K c2=C", "C"),
        ("B { (x: Int, y: Int) in x }", "a=K b2=C", "C"),
        ("B { [1].map { $0 }.count }", "a1=K b=C", "C"),
        ("B { [x = 1] in x + $1 }", "a1=C b=K", "C"),
        ("B(a: { $0 })", "a1C", "C"),
        ("B(a: { $0 })", "a2C", ""),
        ("B(a: { 1 })", "a1C", ""),
        ("B(a: { _ in 1 })", "aC", ""),
        ("B(a: { 1 }, b: { $0 })", "aC bK", ""),
        ("B(a: { 1 }) { $0 }", "aC bK", ""),
        ("B { 1 } b: { $0 }", "aC b1K", "C"),
        ("B { 1 } b: { $0 }", "aC bK", "")
    ])
    func inputs(call: String, parameters: String, uses: String) throws {
        #expect(try Self.uses(call, parameters) == uses)
    }

    @Test("one with a label goes to the next parameter with that label", arguments: [
        ("B(b: { 1 })", "bC", "C"),
        ("B(b: { 1 })", "a=K bC c=K", "C"),
        ("B(b: { 1 }, b: { 2 })", "bC bK", "C"),
        ("B(b: { 1 }, { 2 })", "b...K", "K"),
        ("B({ 1 }, { 2 })", "_C _K", "C"),
        ("B(b: { 1 }) { 2 }", "bC a=K cK", "C")
    ])
    func labelled(call: String, parameters: String, uses: String) throws {
        #expect(try Self.uses(call, parameters) == uses)
    }
}

@testable import SwiftStatsCore
import Testing

/// Stripped and body lines where attributes and braces meet code (PRD §6.6,
/// §7.2): a function or an expression in a closure in an attribute's
/// argument keeps its own lines; an `#if` around an attribute counts no
/// line; an attribute inside a body counts none; and only a real brace is
/// left out of a body.
extension FunctionCollectorTests {
    /// The record named `name` of `source`'s records.
    private static func record(_ name: String, in source: String) -> FunctionRecord? {
        CollectorHarness.collect(source).first { $0.name == name }
    }

    @Test("a function or an expression in a closure in an attribute's argument keeps its lines, and its parent's")
    func functionInAttributeClosure() {
        let source = """
            func f() {
                @W(t: {
                    func h() {
                        print(2)
                    }
                    return h
                }) var y = 0
            }

            """
        let outer = Self.record("f", in: source)
        let inner = Self.record("h", in: source)

        #expect(inner?.strippedLines == 3 && inner?.bodyLines == 1)
        #expect(outer?.strippedLines == 7 && outer?.bodyLines == 5)
        let expression = """
            func f() {
                @W(t: {
                    x in
                    x + 1
                }) var y: Int = 0
                print(y)
            }

            """
        let holder = Self.record("f", in: expression)
        #expect(holder?.strippedLines == 5 && holder?.bodyLines == 3)
    }

    @Test("an #if around a function's attributes counts no stripped line")
    func ifConfigAroundAttributes() {
        let source = "#if DEBUG\n@inline(never)\n#endif\nfunc f() {\n    print(1)\n}\n"

        #expect(Self.record("f", in: source)?.strippedLines == 3)
    }

    @Test("an attribute inside a body counts no body line")
    func attributeInBody() {
        let source = "func f() {\n    @discardableResult\n    func g() -> Int { 1 }\n    _ = g()\n}\n"

        #expect(Self.record("f", in: source)?.bodyLines == 2)
    }

    @Test("a getter's first and last tokens count as body lines unless they are its braces")
    func getterEdgeTokens() {
        let minus = "var y: Int {\n    -\n    1\n}\n"
        let braced = "var z: Int\n{\n    1\n}\n"
        let call = "var x: Int {\n    max(\n        1, 2\n    )\n}\n"

        #expect(Self.record("y", in: minus)?.bodyLines == 2)
        #expect(Self.record("z", in: braced)?.bodyLines == 1)
        #expect(Self.record("x", in: call)?.bodyLines == 3)
    }
}

@testable import SwiftStatsCore
import Testing

/// The parent of a function in a stored property's initial value, an
/// attribute's argument or an enum case's default value (PRD §6.1): none
/// of these is a function, so the parent is the innermost function around
/// it, if there is one, as it is for any other local function.
@Suite("Functions around an initial value")
struct EnclosingRecordTests {
    /// A closure that declares and calls `within()`.
    private static let closure = "{ func within() -> Int { 1 }; return within() }"

    /// The parent key of each function named `within` in `source`.
    private static func parents(in source: String) -> [String?] {
        CollectorHarness.collect(source).filter { $0.name == "within" }.map(\.parentKey)
    }

    @Test(
        "a function in a local type's initial value, attribute or default value has the function around it as parent",
        arguments: [
            ("struct Local { var value: Int = \(closure)() }", "Local::var value: Int = <initializer>"),
            ("struct Local { @W(\(closure)) var value: Int }", "Local::var value: Int <attributes>"),
            ("@W(\(closure)) struct Local {}", "Local::<attributes>"),
            ("enum Local { case one(Int = \(closure)()) }", "Local::case one <default>")
        ]
    )
    func insideAFunction(declaration: String, context: String) {
        let records = CollectorHarness.collect("func holds() {\n\(declaration)\n}")

        #expect(records.map(\.key) == [
            "Lib::func holds()", "Lib::func holds() / \(context) / func within() -> Int"
        ])
        #expect(records.map(\.parentKey) == [nil, "Lib::func holds()"])
        #expect(records.map(\.access) == [.internal, .local])
        #expect(records.allSatisfy { $0.typePath == nil })
        let families = FunctionFamily.families(records.map { FunctionRow($0, snapshotId: 0) })
        #expect(families.map(\.id) == ["Lib::func holds()"])
    }

    @Test("the parent is the innermost function around it, past every initial value between them")
    func innermost() {
        let inner = "struct Deep { var value: Int = \(Self.closure)() }"
        let twice = "func holds() { struct Local { var value: Int = { \(inner); return Deep().value }() } }"
        let nested = """
            func holds() {
                struct Local { var value: Int = { func made() -> Int { \(inner); return 1 }; return made() }() }
            }
            """
        let made = "Lib::func holds() / Local::var value: Int = <initializer> / func made() -> Int"

        #expect(Self.parents(in: twice) == ["Lib::func holds()"])
        #expect(Self.parents(in: nested) == [made])
    }

    @Test("a function in an initial value with no function around it still has no parent", arguments: [
        "struct Host { var value: Int = \(closure)() }",
        "let value: Int = \(closure)()",
        "struct Host { @W(\(closure)) var value: Int }",
        "enum Host { case one(Int = \(closure)()) }",
        "func beside() {}\nstruct Host { var value: Int = \(closure)() }",
        "struct Host { var value: Int = { struct Deep { var value: Int = \(closure)() }; return 1 }() }"
    ])
    func outsideEveryFunction(source: String) {
        #expect(Self.parents(in: source) == [nil])
    }

    @Test("a function whose outer function shares its key with another file's has that file in both its keys")
    func collidingParents() {
        let source = "func holds() { struct Local { var value: Int = \(Self.closure)() } }\n"
        let records = KeyCollisions.resolve(CollectorHarness.collect(files: [
            ("Sources/Lib/A.swift", source), ("Sources/Lib/B.swift", source)
        ])).records
        let within = records.filter { $0.name == "within" }
        let outer = ["Lib::func holds() @ Sources/Lib/A.swift", "Lib::func holds() @ Sources/Lib/B.swift"]

        #expect(within.map(\.parentKey) == outer)
        let rest = " / Local::var value: Int = <initializer> / func within() -> Int"
        #expect(within.map(\.key) == outer.map { $0 + rest })
    }
}

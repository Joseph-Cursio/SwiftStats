import SwiftParser
@testable import SwiftStatsCore
import SwiftSyntax
import Testing

/// Keys a type's scope and the canonical text decide: a local type's
/// members name no file, whatever their modifiers; a file-scoped type
/// declared after another type, or in a private extension, gives its
/// extensions' members the file segment; the text of a `where` clause
/// and of an optional tuple renders as written; and a comma ending a
/// `where` clause is left out of the key (decided 2026-12-01), though
/// the plain canonical text of the clause's node keeps it.
extension FunctionCollectorTests {
    /// The file segment a file-scoped key ends in.
    private static let fileSegment = " @ Sources/Lib/File.swift"

    @Test("the members of a type declared in a function name no file, even private or fileprivate ones")
    func localTypeMembersNameNoFile() {
        let source = """
            func outer() {
                struct L {
                    private func m() {}
                    fileprivate var v: Int { 1 }
                }
            }

            """

        #expect(CollectorHarness.keys(source) == [
            "Lib::func outer()", "Lib::func outer() / L::func m()", "Lib::func outer() / L::var v: Int { get }"
        ])
    }

    @Test(
        "a private type declared after another type gives its extension's members the file segment",
        arguments: ["class A {}", "enum A {}", "actor A {}", "protocol A {}"]
    )
    func fileScopedTypeAfterAnother(opener: String) {
        let source = opener + "\nprivate struct B {}\nextension B { func f() {} }\n"

        #expect(CollectorHarness.keys(source).last == "Lib::B::func f()" + Self.fileSegment)
    }

    @Test("a type declared in a private extension is file-scoped, so its extension's members name the file")
    func typeInPrivateExtension() {
        let source = "struct A {}\nprivate extension A { struct B {} }\nextension A.B { func f() {} }\n"

        #expect(CollectorHarness.keys(source).last?.hasSuffix(Self.fileSegment) == true)
    }

    @Test("an optional tuple return type renders with no space before its question mark")
    func optionalTupleReturn() {
        #expect(CollectorHarness.keys("func pair() -> (Int, Int)? { nil }") == ["Lib::func pair() -> (Int, Int)?"])
    }

    @Test("a comma ending a where clause is left out of the key, of a function, initialiser, subscript or extension")
    func whereClauseTrailingComma() {
        let source = """
            func f<T>() where T: Equatable, T: Hashable, {}
            extension Array where Element: Equatable, { func e() {} }
            struct S {
                init<T>(_: T) where T: Hashable,
                {}
                subscript<T>(_: T) -> Int where T: Hashable, { 0 }
            }

            """

        #expect(CollectorHarness.keys(source) == [
            "Lib::func f<T>() where T: Equatable, T: Hashable",
            "Lib::Array where Element: Equatable::func e()",
            "Lib::S::init<T>(_: T) where T: Hashable",
            "Lib::S::subscript<T>(_: T) -> Int where T: Hashable"
        ])
    }

    /// Plain `render` drops a comma only before `)`, `>` or `]`, so a
    /// node whose last token is a comma keeps it; this also reaches the
    /// comma check with nothing after the comma.
    @Test("the plain canonical text of a where clause keeps a comma ending it, which its key rendering leaves out")
    func whereClauseNodeKeepsItsComma() throws {
        let source = "func f<T>() where T: Equatable, {}"
        let function = try #require(Parser.parse(source: source).statements.first?.item.as(FunctionDeclSyntax.self))
        let clause = try #require(function.genericWhereClause)

        #expect(CanonicalText.render(clause) == "where T: Equatable,")
        #expect(CanonicalText.render(whereClause: clause) == "where T: Equatable")
    }
}

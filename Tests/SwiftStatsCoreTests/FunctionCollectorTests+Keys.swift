import SwiftParser
@testable import SwiftStatsCore
import SwiftSyntax
import Testing

/// Keys a type's scope and the canonical text decide: a local type's
/// members name no file, whatever their modifiers; a file-scoped type
/// declared after another type, or in a private extension, gives its
/// extensions' members the file segment; the text of a `where` clause
/// and of an optional tuple renders as written; the spaces around `&` and
/// `==` don't change a key (since 2026-12-22); and a comma ending a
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

    /// Every spacing Swift takes: `&` can't have a space before it only.
    @Test(
        "an & between types has a space on each side in the key, however it was spaced",
        arguments: ["&", " & ", "& "]
    )
    func compositionSpacing(ampersand: String) {
        let pair = "Box<Int>" + ampersand + "P"
        let source = """
            func take(_ item: any \(pair)\(ampersand)Q) -> (any \(pair))? { nil }
            func nest<T: \(pair)>(_: [T]) where T: \(pair) {}
            extension Array where Element: \(pair) { var first: any \(pair) { self[0] } }
            extension Box<any \(pair)> { func e() {} }

            """

        #expect(CollectorHarness.keys(source) == [
            "Lib::func take(_: any Box<Int> & P & Q) -> (any Box<Int> & P)?",
            "Lib::func nest<T: Box<Int> & P>(_: [T]) where T: Box<Int> & P",
            "Lib::Array where Element: Box<Int> & P::var first: any Box<Int> & P { get }",
            "Lib::Box<any Box<Int> & P>::func e()"
        ])
    }

    @Test(
        "an == in a requirement has a space on each side in the key, however it was spaced",
        arguments: ["==", " == ", " ==", "== "]
    )
    func requirementSpacing(equal: String) {
        let source = """
            func f<T: Sequence>(_: T) where T.Element\(equal)Int {}
            extension Array where Element\(equal)[Int] { func e() {} }
            struct S {
                init<T: Sequence>(_: T) where Int?\(equal)T.Element {}
                subscript<T: Sequence>(_: T) -> Int where Box<Int>\(equal)T.Element { 0 }
            }

            """

        #expect(CollectorHarness.keys(source) == [
            "Lib::func f<T: Sequence>(_: T) where T.Element == Int",
            "Lib::Array where Element == [Int]::func e()",
            "Lib::S::init<T: Sequence>(_: T) where Int? == T.Element",
            "Lib::S::subscript<T: Sequence>(_: T) -> Int where Box<Int> == T.Element"
        ])
    }

    @Test("an operator before its operand has no space after it in the key")
    func prefixOperatorSpacing() {
        let source = """
            func f<T: P & ~Copyable>(_: borrowing T, _: Vector<-1>) {}
            #if !DEBUG && swift(>=6)
            func g() {}
            #endif

            """

        #expect(CollectorHarness.keys(source) == [
            "Lib::func f<T: P & ~Copyable>(_: borrowing T, _: Vector<-1>)",
            "Lib::func g() #if !DEBUG && swift(>=6)"
        ])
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

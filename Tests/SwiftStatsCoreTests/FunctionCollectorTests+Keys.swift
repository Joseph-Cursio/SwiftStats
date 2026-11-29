@testable import SwiftStatsCore
import Testing

/// Keys a type's scope and the canonical text decide: a local type's
/// members name no file, whatever their modifiers; a file-scoped type
/// declared after another type, or in a private extension, gives its
/// extensions' members the file segment; and the text of a `where` clause
/// and of an optional tuple renders as written.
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

    // Whether the trailing comma belongs in the key is left open: only
    // the text before it is pinned.
    @Test("a where clause ending in a comma keeps its requirements in the key")
    func whereClauseTrailingComma() {
        let source = "func f<T>() where T: Equatable, {}\nextension Array where Element: Equatable, { func e() {} }\n"
        let keys = CollectorHarness.keys(source)

        #expect(keys.count == 2)
        #expect(keys.first?.hasPrefix("Lib::func f<T>() where T: Equatable") == true)
        #expect(keys.last?.hasPrefix("Lib::Array where Element: Equatable") == true)
    }
}

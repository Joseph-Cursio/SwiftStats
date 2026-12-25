@testable import SwiftStatsCore
import Testing

/// What caps an extension's members, by the type it extends: each type's
/// scope ends with its declaration, so a public type before an internal
/// one lends it nothing; generic arguments are dropped, so `Plain<Int>`
/// is `Plain`, `Box<Int>.Inner` is `Box.Inner` and `Plain<() -> Void>`,
/// whose `->` closes no bracket, is `Plain`; and another file's
/// file-scoped type is invisible, so it caps nothing. A subscript's
/// accessors take its level, and a local one's are local.
extension FunctionAccessTests {
    /// The access of each record of `source`, by name and accessor kind.
    private static func access(_ source: String) -> [String: FunctionAccess] {
        Dictionary(uniqueKeysWithValues: CollectorHarness.collect(source).map { record in
            (record.name + (record.accessorKind.map { " " + $0 } ?? ""), record.access)
        })
    }

    @Test(
        "a public type's scope ends with it, so an internal type declared after it caps its extension's members",
        arguments: ["public class A {}", "public enum A {}", "public actor A {}", "public protocol A {}"]
    )
    func scopeEndsWithType(opener: String) {
        let source = opener + "\nstruct B {}\nextension B { public func f() {} }\n"

        #expect(Self.access(source)["f"] == .internal)
    }

    @Test("an extension's scope ends with it, so an internal type declared after it caps its own extension")
    func scopeEndsWithExtension() {
        let source = "public struct A {}\nextension A {}\nstruct B {}\nextension B { public func f() {} }\n"

        #expect(Self.access(source)["f"] == .internal)
    }

    @Test("an extension of a specialised type is capped by the type, nested or not, its generic arguments dropped")
    func specialisedExtensions() {
        let source = """
            public struct Box<T> { struct Inner {} }
            struct Plain<T> {}
            extension Plain<Int> { public func f() {} }
            extension Box<Int>.Inner { public func g() {} }
            extension Plain<() -> Void> { public func h() {} }
            extension Box<(Int) -> Int>.Inner { public func i() {} }

            """
        let access = Self.access(source)

        #expect(access["f"] == .internal)
        #expect(access["g"] == .internal)
        #expect(access["h"] == .internal)
        #expect(access["i"] == .internal)
        #expect(TypeAccessIndex.unspecialized("Box<() -> Void>") == "Box")
    }

    @Test("a local type in a closure lends no level to the nested type of its name", arguments: [
        "enum Cap { fileprivate struct In {}; case one(Int = { struct In { let y = 1 }; return In().y }()) }",
        "@Wrapped({ struct In {} }) enum Cap { fileprivate struct In {} }"
    ])
    func closuresOutsideEveryFunction(source: String) {
        #expect(Self.access(source + "\nextension Cap.In { func f() {} }\n")["f"] == .fileprivate)
    }

    @Test("another file's private type caps nothing, at file scope or nested")
    func otherFilesPrivateTypes() {
        let records = CollectorHarness.collect(files: [
            ("Sources/Lib/A.swift", "private struct Thing {}\nstruct Outer { private struct Deep {} }\n"),
            (
                "Sources/Lib/B.swift",
                "extension Thing { public func f() {} }\nextension Outer.Deep { public func g() {} }\n"
            )
        ])
        let access = Dictionary(uniqueKeysWithValues: records.map { ($0.name, $0.access) })

        #expect(access["f"] == .public)
        #expect(access["g"] == .public)
    }

    @Test("a public subscript's accessors are public beside a local function, and a local subscript's are local")
    func subscriptAccessors() {
        let beside = """
            func helper() { func inner() {} }
            public struct S { public subscript(i: Int) -> Int { get { i } set { } } }

            """
        let local = """
            func f() {
                struct L {
                    subscript(i: Int) -> Int { get { i } set { } }
                }
            }

            """
        let besideAccess = Self.access(beside)
        let localAccess = Self.access(local)

        #expect(besideAccess["subscript get"] == .public && besideAccess["subscript set"] == .public)
        #expect(localAccess["subscript get"] == .local && localAccess["subscript set"] == .local)
    }
}

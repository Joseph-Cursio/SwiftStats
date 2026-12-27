@testable import SwiftStatsCore
import Testing

/// Which initialisers of its superclass a class inherits, and so which can
/// only call a closure given to it (issue 65).
@Suite("Inherited initialisers")
struct InheritedInitializerTests {
    /// `ClosureCallersTests.isKept(in:beside:)`, most often of one file.
    private static func kept(in text: String, beside others: [(String, String)] = []) throws -> Bool {
        try ClosureCallersTests.isKept(in: text, beside: others)
    }

    @Test("an initialiser of the class hides one it would inherit only when it overrides one", arguments: [
        ("convenience init(run: () -> Int, n: Int) { }", true),
        ("convenience init(run: () -> Int, n: String) { }", true),
        ("override convenience init(run: () -> Int, n: Int) { }", false),
        ("required convenience init(run: () -> Int, n: Int) { }", false)
    ])
    func hides(own: String, isKept: Bool) throws {
        let base = "class Base { init() { }; convenience init(run: @escaping () -> Int, n: Int) { } }"
        let text = "class Sub: Base { \(own); static let live = Sub(run: { 1 }, n: a) }"

        #expect(try Self.kept(in: text, beside: [("App", base)]) == isKept)
        let calling = base.replacingOccurrences(of: "@escaping ", with: "")
        #expect(try Self.kept(in: text, beside: [("App", calling)]) == false)
    }

    @Test("a class inherits no private initialiser, though its file could use it")
    func inheritedPrivate() throws {
        let sub = "class Sub: Base { static let live = Sub(run: { 1 }); convenience init(run: () -> Int) { } }"
        let base = { (access: String) in
            "class Base { init(n: Int) { }; \(access) init(run: @escaping () -> Int) { } }\n"
        }

        #expect(try Self.kept(in: base("private") + sub) == false)
        #expect(try Self.kept(in: base("private convenience") + sub) == false)
        #expect(try Self.kept(in: base("fileprivate") + sub))
        #expect(try Self.kept(in: base("convenience") + sub))
    }

    @Test("an initialiser of the class counts beside one it would inherit with the same labels", arguments: [
        ("convenience init(run: @escaping () -> Int) { }", true),
        ("convenience init(run: @escaping Work) { }", true),
        ("convenience init(run: @escaping () -> (Swift.Int)) { }", true),
        ("convenience init(run: Int) { }", false),
        ("convenience init(run: @escaping () -> Int, n: Int) { }", false),
        ("convenience init(other: @escaping () -> Int) { }", false)
    ])
    func redeclared(own: String, isKept: Bool) throws {
        let base = """
            typealias Work = () -> Int
            class Base { init(n: Int) { }; convenience init(run: () -> Int) { } }
            """
        let text = "class Sub: Base { \(own); static let live = Sub(run: { 1 }) }"

        #expect(try Self.kept(in: text, beside: [("App", base)]) == isKept)
    }

    @Test("a class inherits no convenience initialiser when it can't see a designated one", arguments: [
        ("init(m: Int) { }", true),
        ("package init(m: Int) { }", true),
        ("public init(m: Int) { }", false),
        ("convenience init(m: Int) { }", false)
    ])
    func unseen(other: String, isKept: Bool) throws {
        let base = "public init(n: Int) { }; public convenience init(run: () -> Int) { }"
        let parent = "open class Base { \(other); \(base) }"
        let text = "class Sub: Base { static let live = Sub(run: { 1 }) }"

        #expect(try Self.kept(in: "import Core\n" + text, beside: [("Core", parent)]) == isKept)
        #expect(try Self.kept(in: text, beside: [("App", parent)]) == false)
    }

    @Test("a class has the initialisers it inherits", arguments: [
        ("", "init(run: () -> Int) { }", false),
        ("", "init(run: @escaping () -> Int) { }", true),
        ("", "init(other: () -> Int) { }", true),
        ("", "init(n: Int) { }; convenience init(run: () -> Int) { }", false),
        ("convenience init(z: Int) { }", "init(run: () -> Int) { }", false),
        ("init(z: Int) { }", "init(run: () -> Int) { }", true),
        ("init(z: Int) { }", "init(n: Int) { }; convenience init(run: () -> Int) { }", true),
        ("override init(n: Int) { }", "init(n: Int) { }; convenience init(run: () -> Int) { }", false),
        (
            "override convenience init(n: Int) { }; init(z: Int) { }",
            "init(n: Int) { }; convenience init(run: () -> Int) { }",
            false
        ),
        ("required init(n: Int) { }", "required init(n: Int) { }; convenience init(run: () -> Int) { }", false),
        (
            "override init(n: Int) { }",
            "init(n: Int) { }; init(n: String) { }; convenience init(run: () -> Int) { }",
            true
        ),
        (
            "override init(n: Int) { }",
            "init(n: Int) { }; init(m: Int) { }; convenience init(run: () -> Int) { }",
            true
        ),
        ("override init() { }", "convenience init(run: () -> Int) { }", false),
        ("#if DEBUG\ninit(z: Int) { }\n#endif", "init(run: () -> Int) { }", true),
        ("#if DEBUG\nconvenience init(z: Int) { }\n#endif", "init(run: () -> Int) { }", false)
    ])
    func inherited(own: String, parent: String, isKept: Bool) throws {
        let live = "\nstatic let live = Sub(run: { 1 }) }"
        let base = "class Base { \(parent) }"
        let shared = "open class Base { \(parent.replacingOccurrences(of: "init", with: "public init")) }"

        #expect(try Self.kept(in: "class Sub: Base { \(own)" + live, beside: [("App", base)]) == isKept)
        #expect(try Self.kept(in: "class Mid: Base { }; class Sub: Mid { \(own)" + live, beside: [("App", base)])
            == isKept)
        #expect(try Self.kept(in: "import Core\nclass Sub: Core.Base { \(own)" + live, beside: [("Core", shared)])
            == isKept)
    }

    @Test("a superclass is found by any name for it", arguments: [
        ("class Sub: Codable, Base", "class Base", false),
        ("class Sub: @unchecked Sendable, Base", "class Base", false),
        ("class Sub: Base & Codable", "class Base", false),
        ("class Sub: Base<Int>", "class Base<T>", false),
        ("typealias Other = Base; class Sub: Other", "class Base", false),
        ("typealias Other = Codable & Base; class Sub: Other", "class Base", false),
        ("class Sub: Codable", "class Base", true),
        ("class Sub: Base", "protocol Base { }; struct Not", true)
    ])
    func superclass(opening: String, base: String, isKept: Bool) throws {
        let text = opening + " { static let live = Sub(run: { 1 }) }"

        #expect(try Self.kept(in: text, beside: [("App", base + " { init(run: () -> Int) { } }")]) == isKept)
    }

    @Test("an initialiser and a typealias a class inherits are read where they are declared")
    func inheritedNames() throws {
        let base = "typealias Work = Int; class Base { typealias Work = () -> Int; init(run: Work) { } }"
        let live = "static let live = Sub(run: { 1 }) }"

        #expect(try Self.kept(in: "class Sub: Base { typealias Work = Int; \(live)", beside: [("App", base)]) == false)
        #expect(try Self.kept(in: "class Sub: Base { init(run: Work) { }; \(live)", beside: [("App", base)]) == false)
        // One another module can't call builds nothing there.
        let core = [("Core", "open class Base { init(run: () -> Int) { } }")]
        #expect(try Self.kept(in: "import Core\nclass Sub: Base { \(live)", beside: core))
        #expect(try Self.kept(in: "@testable import Core\nclass Sub: Base { \(live)", beside: core) == false)
    }
}

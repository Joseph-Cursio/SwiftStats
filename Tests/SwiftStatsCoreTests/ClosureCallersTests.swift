import Foundation
@testable import SwiftStatsCore
import Testing

/// Which initialisers can only call a closure given to them, whatever
/// typealias and module its type is written by and whichever class declares
/// them (issue 65).
@Suite("Closure callers")
struct ClosureCallersTests {
    /// Whether the closures that the file `text` of the module `App` passes
    /// to `init` of the types they are in are kept, by line, where `others`
    /// are the package's other files, each after its module's name.
    private static func kept(in text: String, beside others: [(String, String)] = []) throws -> Bool {
        let files = try ([("App", text)] + others).enumerated().map { index, source in
            let path = "Sources/\(source.0)/\(index).swift"
            return (module: source.0, file: try #require(SourceDecoding.parsedFile(Data(source.1.utf8), path: path)))
        }
        let callers = ClosureCallers(files: files)
        return StoredClosures.starts(in: files[0].file, module: "App", callers: callers).isEmpty == false
    }

    /// A type with an initialiser taking a `type`, given a closure.
    private static func box(_ type: String, holding members: String = "") -> String {
        "struct Box { \(members); init(run: \(type)) { }; static let live = Box(run: { 1 }) }"
    }

    @Test("a typealias is read through others and parentheses", arguments: [
        ("typealias A = () -> Int; typealias B = A", "B", false),
        ("typealias A = () -> Int; typealias B = A; typealias C = B", "C", false),
        ("typealias A = () -> Int; typealias B = (A)", "B", false),
        ("typealias A = () -> Int; typealias B = (A)", "((B))", false),
        ("typealias A = () -> Int", "(A)", false),
        ("typealias A = () -> Int", "@Sendable (A)", false),
        ("typealias A<T> = () -> T; typealias B = A<Int>", "B", false),
        ("enum K { typealias A = () -> Int }; typealias B = K.A", "B", false),
        ("enum K { typealias A = () -> Int }; typealias L = K", "L.A", false),
        ("#if DEBUG\ntypealias A = () -> Int\n#else\ntypealias A = Int\n#endif", "A", false),
        ("typealias A = () -> Int; typealias B = A?", "B", true),
        ("typealias A = () -> Int; typealias B = A", "B?", true),
        ("typealias A = () -> Int; typealias B = A", "(B)?", true),
        ("typealias A = () -> Int; typealias B = A", "@escaping B", true),
        ("typealias A = () -> Int; typealias B = A", "@escaping (B)", true),
        ("typealias A = () -> Int; typealias B = A", "@autoclosure (B)", true),
        ("typealias A = () -> Int; typealias B = A", "B...", true),
        ("typealias A = Int; typealias B = A", "B", true)
    ])
    func typealiases(declared: String, type: String, isKept: Bool) throws {
        #expect(try Self.kept(in: declared + "\n" + Self.box(type)) == isKept)
        #expect(try Self.kept(in: Self.box(type), beside: [("App", declared)]) == isKept)
    }

    @Test("typealiases and classes that name each other end", arguments: [
        "typealias A = A",
        "typealias A = B; typealias B = A",
        "typealias A = B.A; typealias B = A.B",
        "typealias A = (B); typealias B = C; typealias C = B"
    ])
    func cycles(declared: String) throws {
        #expect(try Self.kept(in: declared + "\n" + Self.box("A")))
        let classes = "class P: Q { }; class Q: P { }; class R: S.T { }; class S: R.T { }"
        for name in ["P", "R"] {
            let live = "extension \(name) { static let live = \(name)(run: { 1 }); convenience init(n: A) { } }"
            #expect(try Self.kept(in: [declared, classes, live].joined(separator: "\n")))
        }
    }

    @Test("a typealias in a nearer scope hides one further out", arguments: [
        ("struct A { }", true),
        ("typealias A = Int", true),
        ("typealias A = () -> Int", false),
        ("typealias A = App.A", false),
        ("typealias B = Int", false)
    ])
    func hidden(member: String, isKept: Bool) throws {
        let module = "typealias A = () -> Int"

        #expect(try Self.kept(in: Self.box("A", holding: member), beside: [("App", module)]) == isKept)
        #expect(try Self.kept(in: Self.box("App.A", holding: member), beside: [("App", module)]) == false)
        #expect(try Self.kept(in: "enum Out { \(member)\n\(Self.box("A")) }", beside: [("App", module)]) == isKept)
        let other = "\(module)\nextension Box { \(member) }"
        #expect(try Self.kept(in: Self.box("A"), beside: [("App", other)]) == isKept)
    }

    @Test("a generic parameter, a local type and a file's own typealias hide a module's")
    func hiddenOtherwise() throws {
        let module = [("App", "typealias A = () -> Int")]
        let live = "static let live = Box(run: { 1 })"

        #expect(try Self.kept(in: "struct Box<A> { init(run: A) { }; \(live) }", beside: module))
        #expect(try Self.kept(in: "struct Box { init<A>(run: A) { }; \(live) }", beside: module))
        #expect(try Self.kept(in: "func f() { typealias A = Int\n\(Self.box("A")) }", beside: module))
        #expect(try Self.kept(in: "func f() { typealias A = Int }\n\(Self.box("A"))", beside: module) == false)
        #expect(try Self.kept(in: "private typealias A = Int\n\(Self.box("A"))", beside: module))
        #expect(try Self.kept(in: Self.box("A"), beside: module + [("App", "private typealias A = Int")]) == false)
        #expect(try Self.kept(in: Self.box("A"), beside: [("App", "private typealias A = () -> Int")]))
        // An extension of a nested type doesn't see the members of the type around it.
        let nested = "enum Out { typealias A = Int; struct Box { } }\nextension Out.Box { init(run: A) { }; \(live) }"
        #expect(try Self.kept(in: nested, beside: module) == false)
    }

    @Test("a typealias of a module the file imports is found", arguments: [
        ("import Core", "Work", false),
        ("import Core", "Core.Work", false),
        ("import Core", "(Core.Kinds.Go)", false),
        ("import typealias Core.Work", "Work", false),
        ("@testable import Core", "Hidden", false),
        ("import Umbrella", "Work", false),
        ("import Umbrella", "Core.Work", false),
        ("import Umbrella", "Umbrella.Work", false),
        ("import Core\nimport Foundation", "Data.Load", false),
        ("import Core\nimport Foundation", "Foundation.Data.Load", false),
        ("import Core", "Number", true),
        ("import Core", "Hidden", true),
        ("import Core", "Own", true),
        ("import Core", "@escaping Work", true),
        ("import Core", "Work?", true),
        ("import Other", "Work", true),
        ("import Foundation", "Work", true),
        ("", "Core.Work", true)
    ])
    func otherModules(imported: String, type: String, isKept: Bool) throws {
        let others = [
            ("Core", "public typealias Work = () -> Int; public typealias Number = Int; typealias Hidden = Work"),
            ("Core", "public enum Kinds { public typealias Go = Core.Work }; private typealias Own = Work"),
            ("Umbrella", "@_exported import Core"),
            ("Core", "import Foundation\npublic extension Data { typealias Load = () -> Int }"),
            ("Other", "public typealias Fine = Int")
        ]

        #expect(try Self.kept(in: imported + "\n" + Self.box(type), beside: others) == isKept)
        // The module's own hides one it imports.
        let own = [("App", "typealias Work = Int; enum Kinds { }")]
        if type == "Work" {
            #expect(try Self.kept(in: imported + "\n" + Self.box(type), beside: others + own))
        }
    }

    @Test("an import of one declaration says which module's a name is", arguments: [
        ("import Core\nimport typealias Other.Work", true),
        ("import Other\nimport typealias Core.Work", false),
        ("import Core\nimport struct Other.Box", false),
        ("import Core\nimport Other", true)
    ])
    func oneDeclaration(imports: String, isKept: Bool) throws {
        let others = [
            ("Core", "public typealias Work = () -> Int"),
            ("Other", "public typealias Work = Optional<() -> Int>; public struct Box { }")
        ]

        #expect(try Self.kept(in: imports + "\n" + Self.box("Work"), beside: others) == isKept)
    }

    @Test("Self names the type around it")
    func ownType() throws {
        #expect(try Self.kept(in: Self.box("Self.A", holding: "typealias A = () -> Int")) == false)
        #expect(try Self.kept(in: Self.box("B", holding: "typealias A = () -> Int; typealias B = Self.A")) == false)
        #expect(try Self.kept(in: Self.box("Self.A", holding: "typealias A = Int")))
    }

    @Test("an initialiser of the class hides one it would inherit with the same labels", arguments: [
        ("convenience init(run: @escaping () -> Int) { }", true),
        ("convenience init(run: @escaping Work) { }", true),
        ("convenience init(run: @escaping () -> (Swift.Int)) { }", true),
        ("convenience init(run: Int) { }", true),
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

    @Test("one that an extension in another module adds counts only where that is imported")
    func addedElsewhere() throws {
        let others = [
            ("Core", "public struct Opened { }"),
            ("Far", "import Core\npublic extension Opened { init(run: () -> Int) { } }")
        ]
        let text = "import Core\nextension Opened { static let live = Opened(run: { 1 }) }"

        #expect(try Self.kept(in: text, beside: others))
        #expect(try Self.kept(in: "import Far\n" + text, beside: others) == false)
        // Swift sees a member once any file of the module imports it.
        #expect(try Self.kept(in: text, beside: others + [("App", "import Far")]) == false)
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

    @Test("an extension of another module's type has that type's initialisers", arguments: [
        ("import Core\nextension Opened", false),
        ("import Core\nextension Core.Opened", false),
        ("import Core\ntypealias Other = Opened; extension Other", false),
        ("extension Opened", true)
    ])
    func extended(opening: String, isKept: Bool) throws {
        let core = [("Core", "public struct Opened { public init(run: () -> Int) { } }")]
        let text = opening + " { static let live = Self(run: { 1 }) }"

        #expect(try Self.kept(in: text, beside: core) == isKept)
    }
}

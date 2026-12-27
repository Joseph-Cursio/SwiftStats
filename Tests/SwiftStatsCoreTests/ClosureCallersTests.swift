import Foundation
@testable import SwiftStatsCore
import Testing

/// Which initialisers can only call a closure given to them, whatever
/// typealias and module its type is written by (issue 65).
@Suite("Closure callers")
struct ClosureCallersTests {
    /// Whether the closures that the file `text` of the module `App` passes
    /// to `init` of the types they are in are kept, by line, where `others`
    /// are the package's other files, each after its module's name.
    static func isKept(in text: String, beside others: [(String, String)]) throws -> Bool {
        let files = try ([("App", text)] + others).enumerated().map { index, source in
            let path = "Sources/\(source.0)/\(index).swift"
            return (module: source.0, file: try #require(SourceDecoding.parsedFile(Data(source.1.utf8), path: path)))
        }
        let callers = ClosureCallers(files: files, counts: EntryCounts())
        return StoredClosures.starts(in: files[0].file, module: "App", callers: callers).isEmpty == false
    }

    /// `isKept(in:beside:)`, most often of one file.
    private static func kept(in text: String, beside others: [(String, String)] = []) throws -> Bool {
        try isKept(in: text, beside: others)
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

    // As compiled and run: Swift takes the superclass's when that alone can
    // keep the closure.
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

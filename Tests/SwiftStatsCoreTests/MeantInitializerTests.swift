import Foundation
@testable import SwiftStatsCore
import Testing

/// Which of a type's initialisers a call can mean, among several: by its
/// arguments, by what its file can use and by which ran (issue 146).
@Suite("Meant initialisers")
struct MeantInitializerTests {
    /// Whether the closure that `text`, in the module `App`, gives to `live`
    /// is kept, where `other` is in another file. For `counts`, each line
    /// with `// ran` or `// idle` at its end holds an initialiser that did or
    /// didn't run, and any other initialiser wasn't compiled; without it
    /// nothing is known.
    private static func kept(in text: String, beside other: String = "", counts: Bool = false) throws -> Bool {
        let sources = [text, other]
        let files = try sources.enumerated().map { index, source in
            let file = SourceDecoding.parsedFile(Data(source.utf8), path: "Sources/App/\(index).swift")
            return (module: "App", file: try #require(file))
        }
        let functions = sources.enumerated().flatMap { index, source in
            source.split(separator: "\n", omittingEmptySubsequences: false).enumerated().compactMap { line, code in
                entry(for: String(code), line: line + 1, in: "\(index)")
            }
        }
        let classes = Dictionary(uniqueKeysWithValues: files.enumerated().map { index, file in
            ("\(index)", PackageFileClass.kept(path: file.file.path, module: "App"))
        })
        let ran = counts ? EntryCounts(functions, in: classes) : EntryCounts()
        let callers = ClosureCallers(files: files, counts: ran)
        let live = text.split(separator: "\n", omittingEmptySubsequences: false).firstIndex { $0.contains("live =") }
        return StoredClosures.starts(in: files[0].file, module: "App", callers: callers)
            .contains { $0.line - 1 == live }
    }

    /// The export's entry for the initialiser on `line`, `code`, of `file`.
    private static func entry(for code: String, line: Int, in file: String) -> CoverageExportFunction? {
        guard code.hasSuffix("// ran") || code.hasSuffix("// idle"), let brace = code.range(of: ") { ") else {
            return nil
        }
        let column = code.utf8.distance(from: code.startIndex, to: brace.upperBound) - 1
        let count: Int64 = code.hasSuffix("// ran") ? 1 : 0
        let region = CoverageRegion(
            start: SourcePosition(line: line, column: column),
            end: SourcePosition(line: line, column: column + 1),
            executionCount: count,
            fileID: 0,
            expandedFileID: 0,
            kind: CoverageRegion.codeKind
        )
        return CoverageExportFunction(name: "init\(line)", count: count, filenames: [file], regions: [region])
    }

    @Test("a struct that declares none in its own braces has a memberwise one, which keeps closures", arguments: [
        ("var a: () -> Int", "Box { 1 }", true),
        ("var a: () -> Int", "Box(a: { 1 })", true),
        ("var a: () -> Int, n: Int", "Box(a: { 1 }, n: 2)", true),
        ("var n = 1; var a: () -> Int", "Box { 1 }", true),
        ("var a = { 1 }", "Box { 2 }", true),
        ("var n: Int?; let m = 1; static let s: Int = 1; var c: Int { 1 }; var a: () -> Int", "Box { 1 }", true),
        ("lazy var z: Int = 1; var a: () -> Int { didSet { } }", "Box { 1 }", true),
        ("#if DEBUG\nvar n: Int\n#endif\nvar a: () -> Int", "Box { 1 }", true),
        ("@Wrapped var n: Int; var a: () -> Int", "Box { 1 }", true),
        ("@ListBuilder let a: () -> [Int]", "Box { 1 }", true),
        ("@ListBuilder let a: [Int]", "Box { 1 }", false),
        ("var a: () -> Int, n: Int", "Box { 1 }", false),
        ("let n: Int?; var a: () -> Int", "Box { 1 }", false),
        ("var a: Int", "Box { 1 }", false),
        ("var b: () -> Int { { 1 } }", "Box { 1 }", false),
        ("var a: () -> Int; init(z: Int) { }", "Box { 1 }", false),
        ("private var n: Int; var a: () -> Int", "Box(n: 1) { 1 }", true)
    ])
    func memberwise(properties: String, call: String, isKept: Bool) throws {
        let other = "extension Box { init(make: () -> Int) { }; init(n: Int, make: () -> Int) { } }"
        let text = "struct Box { \(properties)\nstatic let live = \(call) }"

        #expect(try Self.kept(in: text, beside: other) == isKept)
        if call == "Box { 1 }" {
            // A class has none.
            let ofClass = text.replacingOccurrences(of: "struct", with: "class")
            #expect(try Self.kept(in: ofClass, beside: other) == false)
        }
    }

    @Test("a closure with another number of inputs isn't for a property", arguments: [
        ("var onEnd: (() -> Void)?", "init(build: (inout Box) -> Void) { }", "$0.n = 2", false),
        ("var onEnd: ((Int) -> Void)?", "init(build: (inout Box) -> Void) { }", "$0.n = 2", true),
        ("var onEnd = { (a: Int, b: Int) in a }", "init(build: (inout Box) -> Void) { }", "$0.n = 2", false),
        ("var fetch: (Int) -> Int", "init(make: () -> Int) { }", "$0 + 1", true),
        ("var fetch: (Int) -> Int", "init(make: () -> Int) { }", "[1].map { [x = $0] in x }.count", true),
        ("var fetch: (Int, Int) -> Int", "init(make: Make) { }", "1", false),
        ("var fetch: (Item) -> Int", "init(make: () -> Int) { }", "1", true),
        ("var fetch: (Void) -> Int", "init(make: () -> Int) { }", "1", true)
    ])
    func inputs(property: String, declared: String, closure: String, isKept: Bool) throws {
        let text = "struct Box<Item> { var n = 1; \(property)\nstatic var live = Box { \(closure) } }"

        let other = "typealias Make = () -> Int; extension Box { \(declared) }"
        #expect(try Self.kept(in: text, beside: other) == isKept)
    }

    @Test("a closure with none is for a function's type whose one input can be Void", arguments: [
        ("(Void) -> Int", true),
        ("(()) -> Int", true),
        ("(Swift.Void) -> Int", true),
        ("(Tap) -> Int", true),
        ("(inout Tap) -> Int", true),
        ("(Item.Value) -> Int", true),
        ("(Space.In) -> Int", true),
        ("(repeat each Item) -> Int", true),
        ("(Void?) -> Int", false),
        ("(Void, Int) -> Int", false),
        ("(Count) -> Int", false),
        ("(Box) -> Int", false),
        ("(Elsewhere) -> Int", false),
        ("(Elsewhere.Value) -> Int", false)
    ])
    func voidInput(type: String, isKept: Bool) throws {
        let text = "struct Box<Item> { let onTap: \(type)\nstatic var live = Box(onTap: { 1 }) }"
        let names = "typealias Tap = Void; typealias Count = Int; enum Space<T> { typealias In = T }"

        #expect(try Self.kept(in: text, beside: names + "; extension Box { init(onTap: () -> Int) { } }") == isKept)
    }

    @Test("one of an unknown type keeps a closure only when no other is surely a function's", arguments: [
        "Comparator", "Dispatch.Handler?", "Any", "Item", "Color", "Same<() -> Int>", "Shade"
    ])
    func unknownType(type: String) throws {
        let names = "typealias Same<T> = T; typealias Shade = Color; "
        let called = names + "extension Box { init(sort: () -> Int) { } }"
        let kept = names + "extension Box { init(sort: @escaping () -> Int) { } }"

        for call in ["Box { 1 }", "Box(sort: { 1 })"] {
            let several = ["let sort: \(type)", "init(sort: \(type), n: Int = 1) { }", "init<S: Shape>(sort: S) { }"]
            for declared in several {
                let text = "struct Box<Item> { \(declared)\nstatic var live = \(call) }"
                #expect(try Self.kept(in: text, beside: names))
                #expect(try Self.kept(in: text, beside: called) == false)
                #expect(try Self.kept(in: text, beside: kept))
            }
        }
    }

    @Test("only a function's type is @escaping, and one that a branch of an #if gives a function's is one", arguments: [
        "@escaping Comparator", "@escaping Dispatch.Handler", "@escaping Shade", "Tap", "Pat"
    ])
    func surelyFunctions(type: String) throws {
        let names = "typealias Shade = Color\n#if A\ntypealias Tap = Color?\ntypealias Pat = (() -> Int)?\n"
            + "#else\ntypealias Tap = (() -> Int)?\ntypealias Pat = Color?\n#endif\n"
        let called = names + "extension Box { init(make: () -> Int) { } }"

        for call in ["Box { 1 }", "Box(sort: { 1 })"] {
            let text = "struct Box { init(sort: \(type)) { }\nstatic var live = \(call) }"
            #expect(try Self.kept(in: text, beside: called))
        }
    }

    // The closure is the second, and the first is for one of the type.
    @Test("one of a type of which nothing is known can take a closure", arguments: [
        ("Comparator", true),
        ("Comparator?", true),
        ("Dispatch.Handler", true),
        ("Any", true),
        ("any Sendable", true),
        ("Item", true),
        ("Same<() -> Int>", true),
        ("repeat each Part", true),
        ("Int", false),
        ("Foundation.URL?", false),
        ("[Comparator]", false),
        ("Other", false),
        ("any Comparable", false),
        ("some Comparable", false),
        ("(Comparator, Int)", false)
    ])
    func unknownTypeTaking(type: String, isTaking: Bool) throws {
        let declared = "init<each Part>(sort: \(type), run: () -> Int) { }"
        let text = "struct Box<Item> { \(declared)\nstatic var page = Box { 1 }\nrun: /* live = */ { 2 } }"

        // One that no call can mean leaves the closure kept.
        #expect(try Self.kept(in: text, beside: "struct Other { }; typealias Same<T> = T") != isTaking)
    }

    @Test("a first trailing closure is for a function's type before one of which nothing is known", arguments: [
        ("style: Style = .plain, run: () -> Int = { 1 }", false),
        ("style: Shade = .plain, run: () -> Int = { 1 }", false),
        ("style: Kind = .plain, run: () -> Int = { 1 }", false),
        ("style: Style = .plain, run: (() -> Int)? = nil", true),
        ("run: () -> Int = { 1 }, style: Style = .plain", false),
        ("style: Style = .plain", true)
    ])
    func unknownTypeFirst(parameters: String, isKept: Bool) throws {
        let declared = "typealias Shade = Style; init<Kind: Shape>(\(parameters)) { }"
        let text = "struct Box { \(declared)\nstatic let live = Box { 1 } }"

        #expect(try Self.kept(in: text) == isKept)
    }

    @Test("a parameter pack takes any number of arguments, and a closure over one any number of inputs", arguments: [
        ("init<each T>(_ v: repeat each T, run: () -> Int) { }", "Box(1, \"a\", run: { 1 })", false),
        ("init<each T>(_ v: repeat each T, run: () -> Int) { }", "Box { 1 }", false),
        ("init<each T>(_ v: repeat each T, run: (repeat each T) -> Int) { }", "Box(1, 2, run: { $0 + $1 })", false),
        ("init<each T>(_ v: repeat each T, run: @escaping (repeat each T) -> Int) { }", "Box(1, 2) { $0 + $1 }", true),
        ("init<each T>(_ v: repeat each T) { }", "Box({ 1 }, 2)", true)
    ])
    func packs(declared: String, call: String, isKept: Bool) throws {
        let other = "extension Box { init(n: Int, run: () -> Int) { } }"

        #expect(try Self.kept(in: "class Box { \(declared)\nstatic let live = \(call) }", beside: other) == isKept)
    }

    @Test("a property with a result builder calls the closure, but for a function's", arguments: [
        ("@ListBuilder let items: [Int]", false),
        ("@ListBuilder let items: Items", false),
        ("typealias Items = Listing; @ListBuilder let items: Items", false),
        ("@ListBuilder let items: () -> [Int]", true),
        ("@Listed let items: Items", true)
    ])
    func builderProperty(property: String, isKept: Bool) throws {
        #expect(try Self.kept(in: "struct Page { \(property)\nstatic let live = Page { 1; 2 } }") == isKept)
    }

    @Test("a memberwise one that must be given what only its file can use is meant only there")
    func hiddenMemberwise() throws {
        let other = "struct Box { private var n: Int; var a: () -> Int; init(n: Int, make: () -> Int) { } }"
        let text = "extension Box { static let live = Box(n: 1) { 1 } }"
        let members = other.replacingOccurrences(of: "; init", with: " }; extension Box { init")

        #expect(try Self.kept(in: text, beside: members) == false)
        #expect(try Self.kept(in: text, beside: members.replacingOccurrences(of: "private ", with: "")))
        #expect(try Self.kept(in: text + "\n" + members))
    }

    @Test("one in another file that the call's can't use hides none that the class inherits", arguments: [
        ("private convenience init(run: @escaping () -> Int) { }", false),
        ("fileprivate convenience init(run: @escaping () -> Int) { }", false),
        ("convenience init(run: @escaping () -> Int) { }", true),
        ("private init(run: @escaping () -> Int) { }", true)
    ])
    func hidden(own: String, isKept: Bool) throws {
        let base = "class Base { init(n: Int) { }; convenience init(run: () -> Int) { } }"
        let live = "static let live = Sub(run: { 1 })"

        #expect(try Self.kept(in: base + "\nextension Sub { \(live) }", beside: "class Sub: Base { \(own) }") == isKept)
        // In its own file it is the class's.
        #expect(try Self.kept(in: base + "\nclass Sub: Base { \(own); \(live) }"))
    }

    @Test("one in an #if counts when it was compiled")
    func conditional() throws {
        let base = "class Base {\ninit(n: Int) { } // ran\nconvenience init(run: () -> Int) { } // ran\n}\n"
        let text = base + "class Sub: Base { static let live = Sub(run: { 1 }) }"
        let own = "#if DEBUG\nextension Sub {\nconvenience init(run: @escaping () -> Int) { }"

        #expect(try Self.kept(in: text, beside: own + "\n}\n#endif", counts: true) == false)
        #expect(try Self.kept(in: text, beside: own + " // ran\n}\n#endif", counts: true))
        #expect(try Self.kept(in: text, beside: own + "\n}\n#endif"))
        // One of the superclass's that was compiled must be overridden too.
        let parent = "class Base {\ninit(n: Int) { } // ran\n#if DEBUG\ninit(m: Int) { } // ran\n#endif\n"
            + "convenience init(run: () -> Int) { } // ran\n}\n"
        let one = "class Sub: Base {\noverride init(n: Int) { } // ran\nstatic let live = Sub(run: { 1 })\n"
        #expect(try Self.kept(in: parent + one + "}", counts: true))
        #expect(try Self.kept(in: parent + one + "override init(m: Int) { } // ran\n}", counts: true) == false)
        // A designated one that wasn't compiled leaves the class what it inherits.
        let designated = "class Sub: Base {\nstatic let live = Sub(run: { 1 })\n#if DEBUG\ninit(z: Int) { }"
        #expect(try Self.kept(in: base + designated + "\n#endif\n}", counts: true) == false)
        #expect(try Self.kept(in: base + designated + " // idle\n#endif\n}", counts: true))
        #expect(try Self.kept(in: base + designated + "\n#endif\n}"))
    }

    @Test("of several that could be meant, one that can keep the closure is enough, but not one that never ran")
    func several() throws {
        let live = "class Box {\nstatic let live = Box { 1 }\n"
        let keeping = "init(keep: @escaping () -> Int) { }"
        let calling = "init(call: () -> Int) { }"

        #expect(try Self.kept(in: live + keeping + "\n" + calling + "\n}"))
        #expect(try Self.kept(in: live + keeping + " // ran\n" + calling + " // ran\n}", counts: true))
        #expect(try Self.kept(in: live + keeping + " // ran\n" + calling + " // idle\n}", counts: true))
        #expect(try Self.kept(in: live + keeping + " // idle\n" + calling + " // ran\n}", counts: true) == false)
    }
}

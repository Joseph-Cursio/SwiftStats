import SwiftParser
@testable import SwiftStatsCore
import SwiftSyntax
import Testing

/// Functions declared in a closure in an attribute's argument (PRD §6.1,
/// decided 2026-12-19): on a member variable, a global or a type they are
/// keyed under that declaration's attributes, as under a stored property's
/// initialiser, so they are no members of the type around it. Their keys
/// are SwiftCodeMetrics' for the same functions.
@Suite("Functions in an attribute's argument")
struct AttributeContextTests {
    /// A source and the keys of its functions.
    struct Sample: Sendable, CustomTestStringConvertible {
        /// What holds the attribute.
        let title: String
        /// The source.
        let source: String
        /// The keys of the functions in the attribute, in source order.
        let keys: [String]

        /// The title.
        var testDescription: String {
            title
        }
    }

    /// The file segment a file-scoped key ends in.
    private static let fileSegment = " @ Sources/Lib/File.swift"
    /// A closure that declares a type `Wrap` with a function.
    private static let wrap = "{ struct Wrap { func fit() {} } }"

    /// Attributes on variables.
    static let variables = [
        Sample(
            title: "a member variable",
            source: "struct Host { @W(\(wrap)) var worn: Int }",
            keys: ["Lib::Host::var worn: Int <attributes> / Wrap::func fit()"]
        ),
        Sample(
            title: "a static variable with no written type",
            source: "struct Host { @W(\(wrap)) static var worn = 1 }",
            keys: ["Lib::Host::static var worn <attributes> / Wrap::func fit()"]
        ),
        Sample(
            title: "a global",
            source: "@W(\(wrap)) var worn: Int = 1",
            keys: ["Lib::var worn: Int <attributes> / Wrap::func fit()"]
        ),
        Sample(
            title: "a private variable",
            source: "struct Host { @W(\(wrap)) private var worn: Int }",
            keys: ["Lib::Host::var worn: Int <attributes>\(fileSegment) / Wrap::func fit()"]
        ),
        Sample(
            title: "a fileprivate global that binds two names",
            source: "@W(\(wrap)) fileprivate let (left, right): (Int, Int) = (1, 2)",
            keys: ["Lib::let (left, right): (Int, Int) <attributes>\(fileSegment) / Wrap::func fit()"]
        ),
        Sample(
            title: "a variable of a private extension",
            source: "private extension Host { @W(\(wrap)) static var worn: Int }",
            keys: ["Lib::Host::static var worn: Int <attributes>\(fileSegment) / Wrap::func fit()"]
        ),
        Sample(
            title: "a variable whose setter alone is private",
            source: "struct Host { @W(\(wrap)) private(set) var worn: Int }",
            keys: ["Lib::Host::var worn: Int <attributes> / Wrap::func fit()"]
        ),
        Sample(
            title: "two bindings of one variable",
            source: "class Host { @W(\(wrap)) class var first: Int, second: String }",
            keys: ["Lib::Host::class var first: Int, second: String <attributes> / Wrap::func fit()"]
        ),
        Sample(
            title: "a computed property, beside its getter",
            source: "struct Host { @W(\(wrap)) var worn: Int { 1 } }",
            keys: ["Lib::Host::var worn: Int <attributes> / Wrap::func fit()"]
        ),
        Sample(
            title: "a variable inside #if",
            source: "struct Host {\n#if DEBUG\n@W(\(wrap)) var worn: Int\n#endif\n}",
            keys: ["Lib::Host::var worn: Int <attributes> #if DEBUG / Wrap::func fit()"]
        )
    ]

    /// A type's own attributes.
    static let types = [
        ("struct", "struct"), ("class", "final class"), ("enum", "enum"), ("actor", "actor"),
        ("protocol", "protocol"), ("extension", "extension")
    ].map { name, opener in
        Sample(
            title: "a type's own attribute: \(name)",
            source: "@W(\(wrap)) \(opener) Host {}",
            keys: ["Lib::Host::<attributes> / Wrap::func fit()"]
        )
    } + [
        Sample(
            title: "a private type's own attribute",
            source: "@W(\(wrap)) private struct Host {}",
            keys: ["Lib::Host::<attributes>\(fileSegment) / Wrap::func fit()"]
        )
    ]

    /// The forms an attribute list and a closure take.
    static let forms = [
        Sample(
            title: "attributes in both branches of an #if in the list",
            source: "struct Host {\n#if DEBUG\n@W(\(wrap))\n#else\n@W(\(wrap))\n#endif\nvar worn: Int\n}",
            keys: [
                "Lib::Host::var worn: Int <attributes> / Wrap::func fit() #if DEBUG",
                "Lib::Host::var worn: Int <attributes> / Wrap::func fit() #if !(DEBUG)"
            ]
        ),
        Sample(
            title: "several attributes of one variable",
            source: "struct Host { @A @W(\(wrap)) @B(1) @W(\(wrap)) var worn: Int }",
            keys: [
                "Lib::Host::var worn: Int <attributes> / Wrap::func fit()",
                "Lib::Host::var worn: Int <attributes> / Wrap::func fit() #2"
            ]
        ),
        Sample(
            title: "a function with no local type around it, in a nested closure",
            source: "struct Host { @W({ { func fit() {} }() }) var worn: Int }",
            keys: ["Lib::Host::var worn: Int <attributes> / func fit()"]
        ),
        Sample(
            title: "an attribute in a type the closure declares",
            source: "struct Host { @W({ struct Wrap { @V({ func fit() {} }) var inner: Int } }) var worn: Int }",
            keys: ["Lib::Host::var worn: Int <attributes> / Wrap::var inner: Int <attributes> / func fit()"]
        )
    ]

    /// The keys SwiftCodeMetrics gives `source`'s functions.
    private static func metricsKeys(_ source: String) throws -> Set<String> {
        let harness = try SyntaxCouplingHarness.single(source)
        return Set(harness.syntax.modules.flatMap(\.analysis.functions).map(\.key.description))
    }

    @Test(
        "a function in an attribute's argument is local to it, with no type path, and has SwiftCodeMetrics' key",
        arguments: variables + types + forms
    )
    func keysUnderTheAttributes(sample: Sample) throws {
        let records = CollectorHarness.collect(sample.source)
        let found = records.filter { $0.name == "fit" }

        #expect(found.map(\.key) == sample.keys)
        #expect(found.allSatisfy { $0.access == .local })
        #expect(found.allSatisfy { $0.typePath == nil && $0.typeFile == nil && $0.parentKey == nil })
        #expect(try Self.metricsKeys(sample.source).isSuperset(of: records.map(\.key)))
    }

    @Test("every kind of function of a local type in an attribute's argument is local, and nested ones keep a parent")
    func membersOfALocalType() throws {
        let source = """
            struct Host {
                @W({
                    struct Wrap {
                        init() {}
                        var size: Int { 1 }
                        subscript(at: Int) -> Int { at }
                        func outer() { func inner() {} }
                    }
                })
                var worn: Int
            }

            """
        let scope = "Lib::Host::var worn: Int <attributes> / Wrap::"
        let records = CollectorHarness.collect(source)

        #expect(records.map(\.key) == [
            scope + "init()",
            scope + "var size: Int { get }",
            scope + "subscript(_: Int) -> Int",
            scope + "func outer()",
            scope + "func outer() / func inner()"
        ])
        #expect(records.map(\.parentKey) == [nil, nil, nil, nil, scope + "func outer()"])
        #expect(records.allSatisfy { $0.access == .local && $0.typePath == nil })
        #expect(try Self.metricsKeys(source).isSuperset(of: records.map(\.key)))
    }

    @Test("a subscript with explicit accessors in such a type keeps them as its own, local as it is")
    func accessorsOfALocalSubscript() {
        let local = "struct Wrap { subscript(at: Int) -> Int { get { at } set {} } }"
        let source = "struct Host { @W({ \(local) }) var worn: Int }"
        let owner = "Lib::Host::var worn: Int <attributes> / Wrap::subscript(_: Int) -> Int"
        let records = CollectorHarness.collect(source)

        #expect(records.map(\.key) == [owner, owner + " / { get }", owner + " / { set }"])
        #expect(records.map(\.parentKey) == [nil, owner, owner])
        #expect(records.allSatisfy { $0.access == .local && $0.typePath == nil })
    }

    @Test("a nested type and a local type of its name in an attribute's argument don't share a type path")
    func namesakeOfANestedType() {
        let source = """
            private extension Host {
                @Wrapped(make: { struct Wrap { func local() -> Int { 1 } }; return Wrap().local() })
                static var wrapped: Int
            }
            extension Host { struct Wrap { func nested() -> Int { 1 } } }

            """
        let records = CollectorHarness.collect(source)

        #expect(records.map(\.typePath) == [nil, "Host.Wrap"])
        #expect(records.map(\.access) == [.local, .internal])
        let selectors = CollectorHarness.walked(source).selectors
        #expect(records.map { selectors[$0.range.start] != nil } == [false, true])
    }

    @Test("a function in an attribute of a func, init, deinit, subscript or accessor, or in a func, has it as parent")
    func attributesInsideRecords() throws {
        let source = """
            class Host {
                @W({ func fit() {} }) func worn() {}
                @W({ func fit() {} }) init() {}
                @W({ func fit() {} }) deinit {}
                @W({ func fit() {} }) subscript(at: Int) -> Int { at }
                var size: Int { @W({ func fit() {} }) get { 1 } }
                func holder() { @W({ func fit() {} }) var worn = 1 }
            }

            """
        let records = CollectorHarness.collect(source)
        let parents = [
            "func worn()", "init()", "deinit", "subscript(_: Int) -> Int", "var size: Int { get }", "func holder()"
        ].map { "Lib::Host::" + $0 }
        let found = records.filter { $0.name == "fit" }

        #expect(found.map(\.parentKey) == parents)
        #expect(found.map(\.key) == parents.map { $0 + " / func fit()" })
        #expect(found.allSatisfy { $0.access == .local && $0.typePath == nil })
        #expect(try Self.metricsKeys(source).isSuperset(of: found.map(\.key)))
    }

    @Test("the attributes of local types of one name in sibling blocks are numbered, as SwiftCodeMetrics numbers them")
    func siblingLocalTypes() throws {
        let local = "struct Wrap { @W({ func fit() {} }) var worn: Int }"
        // An attribute with no arguments opens no context, so it isn't counted.
        let plain = "struct Wrap { @W var worn: Int }"
        let source = "func outer() { do { \(plain) }; if true { \(local) } else { \(local) } }"
        let scope = "Lib::func outer() / Wrap::var worn: Int <attributes>"
        let found = CollectorHarness.collect(source).filter { $0.name == "fit" }

        #expect(found.map(\.key) == [scope + " / func fit()", scope + " #2 / func fit()"])
        #expect(found.allSatisfy { $0.access == .local && $0.parentKey == "Lib::func outer()" })
        #expect(try Self.metricsKeys(source).isSuperset(of: found.map(\.key)))
    }

    @Test(
        "only a member variable's, a global's or a type's attributes open a context",
        arguments: [
            ("struct Host { @W(1) var worn: Int }", "var worn: Int <attributes>"),
            ("#if DEBUG\n@W(1) var worn = 1\n#endif", "var worn <attributes>"),
            ("@W(1) struct Host {}", "<attributes>"),
            ("func outer() { @W(1) var worn = 1 }", nil),
            ("let made = { @W(1) var worn = 1 }", nil),
            ("func outer() {\n#if DEBUG\n@W(1) var worn = 1\n#endif\n}", nil),
            ("@W(1) func outer() {}", nil),
            ("enum Host { @W(1) case worn }", nil)
        ]
    )
    func contextOfAnAttributeList(source: String, context: String?) throws {
        let tree = Parser.parse(source: source)
        let attribute = try #require(tree.tokens(viewMode: .sourceAccurate).first { $0.tokenKind == .atSign })
        let list = try #require(attribute.parent?.parent?.as(AttributeListSyntax.self))

        #expect(DeclarationRenderer.attributeContext(of: list) == context)
    }
}

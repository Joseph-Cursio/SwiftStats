import SwiftParser
@testable import SwiftStatsCore
import Testing

/// Which types a file declares file-scoped (PRD §6.1, §7.5): a type local
/// to a getter, a closure or a function body of a `private extension` is
/// in a scope of its own, so it doesn't give its file to a type of its
/// name nested in the extended type.
@Suite("File-scoped types")
struct FileScopedTypesTests {
    /// A member of a `private extension Host` that declares a local
    /// `Inner`.
    struct Member: Sendable, CustomTestStringConvertible {
        /// What holds the local type.
        let title: String
        /// The member.
        let text: String

        /// The title.
        var testDescription: String {
            title
        }
    }

    /// The file every source is read as.
    private static let file = "Sources/Lib/File.swift"
    /// The file segment a file-scoped key ends in.
    private static let fileSegment = " @ " + file

    /// The members whose local type isn't in a code block: before
    /// 2026-12-18 it was taken as `Host.Inner` of the private extension.
    static let outsideCodeBlocks = [
        Member(title: "a short getter", text: "var made: Int { struct Inner {}; return 1 }"),
        Member(title: "a subscript's short getter", text: "subscript(at: Int) -> Int { struct Inner {}; return at }"),
        Member(title: "a closure", text: "static let made: Int = { struct Inner {}; return 1 }()"),
        Member(title: "a default argument's closure", text: "func made(_: () -> Void = { struct Inner {} }) {}")
    ]

    /// The members whose local type is in a code block.
    static let insideCodeBlocks = [
        Member(title: "a method", text: "func made() { struct Inner {} }"),
        Member(title: "a full getter", text: "var made: Int { get { struct Inner {}; return 1 } }"),
        Member(title: "an observer", text: "static var made = 1 { didSet { struct Inner {} } }")
    ]

    /// A file with `member` and a type `Hidden` in a `private extension
    /// Host`, a `Host.Inner` with a function that nothing makes private,
    /// and an extension of each.
    private static func source(_ member: Member) -> String {
        """
        struct Host {}
        private extension Host {
            \(member.text)
            struct Hidden {}
        }
        extension Host { struct Inner { func within() {} } }
        extension Host.Inner { func open() {} }
        extension Host.Hidden { func closed() {} }

        """
    }

    @Test(
        "a type local to a private extension's member gives its namesake no file, and a private type keeps its own",
        arguments: outsideCodeBlocks + insideCodeBlocks
    )
    func namesakeOfLocalType(member: Member) throws {
        let source = Self.source(member)
        let paths = FileScopedTypes.paths(in: Parser.parse(source: source))
        let types = CollectorHarness.types(source)
        let inner = try #require(types.first { $0.name == "Host.Inner" })
        let hidden = try #require(types.first { $0.name == "Host.Hidden" })

        #expect(paths == ["Host.Hidden"])
        #expect(types.contains { $0.name == "Inner" && $0.isLocal })
        #expect(TypeIdentity(inner, fileScopedTypes: paths).typeFile.isEmpty)
        #expect(TypeOwner.of(inner, fileScopedTypes: paths) == "Lib::Host.Inner")
        #expect(TypeIdentity(hidden, fileScopedTypes: paths).typeFile == Self.file)
        #expect(TypeOwner.of(hidden, fileScopedTypes: paths) == "Lib::Host.Hidden" + Self.fileSegment)
    }

    @Test(
        "a function of such a namesake has no file in its key or for its type, and one of a private type has both",
        arguments: outsideCodeBlocks + insideCodeBlocks
    )
    func namesakeFunctionKeys(member: Member) throws {
        let records = CollectorHarness.collect(Self.source(member))
        let within = try #require(records.first { $0.name == "within" })
        let open = try #require(records.first { $0.name == "open" })
        let closed = try #require(records.first { $0.name == "closed" })

        #expect(within.key == "Lib::Host.Inner::func within()")
        #expect(within.typeFile == nil)
        #expect(open.key == "Lib::Host.Inner::func open()")
        #expect(open.typeFile == nil)
        #expect(closed.key == "Lib::Host.Hidden::func closed()" + Self.fileSegment)
        #expect(closed.typeFile == Self.file)
    }

    @Test(
        "the coupling identity of such a namesake has no file, as SwiftCodeMetrics', so the scan doesn't warn",
        arguments: outsideCodeBlocks + insideCodeBlocks
    )
    func namesakeCoupling(member: Member) throws {
        let built = try SyntaxCouplingHarness.single(Self.source(member)).built()
        let files = built.report.types.filter { $0.typePath.hasPrefix("Host.") }.map { [$0.typePath, $0.typeFile] }

        #expect(files == [["Host.Hidden", Self.file], ["Host.Inner", ""]])
        #expect(built.warnings.contains { $0.message.contains("file-scoped") } == false)
    }

    /// SwiftCodeMetrics' issue 16 example with `member` in the private
    /// extension: a `Deep` declared in an extension of the namesake, and a
    /// second file that stores a `Deep` and extends it. Before SwiftCodeMetrics
    /// 0.3.1 its walk had the gap `FileScopedTypes` had until 2026-12-18, so
    /// it gave `Deep` the file: the scan warned that the two disagree on it,
    /// and the second file's edge and extension found no type. The closure
    /// still warns of its own `Inner`: a local type in a stored property's
    /// closure has no function record to join.
    @Test(
        "a type in an extension of such a namesake has no file, as in SwiftCodeMetrics, and nothing warns of it",
        arguments: outsideCodeBlocks + insideCodeBlocks
    )
    func namesakeExtensionType(member: Member) throws {
        let first = "struct Host {}\nprivate extension Host { \(member.text) }\n"
            + "extension Host { struct Inner {} }\nextension Host.Inner { struct Deep {} }\n"
        let second = "struct User { let deep: Host.Inner.Deep }\n"
            + "extension Host.Inner.Deep { func run() -> Int { 1 } }\n"
        let files = [(name: "A.swift", source: first), (name: "B.swift", source: second)]
        let built = try SyntaxCouplingHarness.files(files).built()
        let deep = try #require(built.report.types.first { $0.typePath == "Host.Inner.Deep" })

        #expect(deep.typeFile.isEmpty)
        #expect(built.report.typeEdges.map { "\($0.source.typePath) -> \($0.target.typePath)" } == [
            "User -> Host.Inner.Deep"
        ])
        #expect(built.warnings.allSatisfy { $0.message.hasPrefix("local type Inner in Sources/Lib/A.swift: ") })
    }

    @Test(
        "a private type keeps its file beside a local type of its own name",
        arguments: outsideCodeBlocks + insideCodeBlocks
    )
    func privateNamesake(member: Member) {
        let source = "struct Host {}\nprivate extension Host { \(member.text) }\n"
            + "extension Host { private struct Inner {} }\nextension Host.Inner { func open() {} }\n"

        #expect(FileScopedTypes.paths(in: Parser.parse(source: source)) == ["Host.Inner"])
        #expect(CollectorHarness.keys(source).last == "Lib::Host.Inner::func open()" + Self.fileSegment)
    }
}

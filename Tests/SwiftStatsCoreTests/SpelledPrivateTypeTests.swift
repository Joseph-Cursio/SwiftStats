//
//  SpelledPrivateTypeTests.swift
//  SwiftStatsCoreTests
//
//  A `private struct` and a visible one in one file, whose names differ
//  only in how an accent is encoded: two types to Swift, equal to
//  `String`'s `==` (issue 77). The private one doesn't make the other
//  file-scoped, and each keeps its own members' access level and its own
//  syntax type. One private in both spellings keeps both.
//

import SwiftParser
@testable import SwiftStatsCore
import Testing

/// A private type and a visible one of two spellings of one name.
@Suite("A private type and a visible one whose names differ only in Unicode form")
struct SpelledPrivateTypeTests {
    /// The file every source is read as.
    private static let file = "Sources/Lib/File.swift"
    /// The file segment a file-scoped key ends in.
    private static let fileSegment = " @ " + file

    /// A file declaring `names[0]` private and `names[1]` not, the private
    /// one first or last, and an extension of each.
    private static func source(_ names: [String], privateFirst: Bool) -> String {
        let hidden = "private struct \(names[0]) { struct Near {}; func one() {} }"
        let shown = "struct \(names[1]) { struct Far {}; func two() {} }"
        let types = privateFirst ? [hidden, shown] : [shown, hidden]
        let extensions = ["extension \(names[0]) { func three() {} }", "extension \(names[1]) { func four() {} }"]
        return (types + extensions).joined(separator: "\n") + "\n"
    }

    @Test("""
        the visible type and what is nested in it have no file, in an identity and as an owner; the private one \
        and what is nested in it have
        """, arguments: SpelledTypeTests.orders, [true, false])
    func identities(names: [String], privateFirst: Bool) {
        let source = Self.source(names, privateFirst: privateFirst)
        let paths = FileScopedTypes.paths(in: Parser.parse(source: source))
        let types = CollectorHarness.types(source).filter { $0.kind != .extensionDeclaration }

        #expect(types.count == 4)
        for type in types {
            let isHidden = type.name.utf8.starts(with: names[0].utf8)
            #expect(TypeIdentity(type, fileScopedTypes: paths).typeFile == (isHidden ? Self.file : ""))
            #expect(TypeOwner.of(type, fileScopedTypes: paths).hasSuffix(Self.fileSegment) == isHidden)
        }
    }

    @Test("""
        a function of the visible type, in its body or an extension, has no file in its key or for its type and \
        is internal; one of the private type has both and is fileprivate
        """, arguments: SpelledTypeTests.orders, [true, false])
    func functions(names: [String], privateFirst: Bool) throws {
        let records = CollectorHarness.collect(Self.source(names, privateFirst: privateFirst))
        let byName = Dictionary(uniqueKeysWithValues: records.map { ($0.name, $0) })

        for name in ["one", "three"] {
            let record = try #require(byName[name])
            #expect(record.key.hasSuffix(Self.fileSegment) && record.typeFile == Self.file)
            #expect(record.access == .fileprivate, "\(name)")
        }
        for name in ["two", "four"] {
            let record = try #require(byName[name])
            #expect(record.key.hasSuffix("::func \(name)()") && record.typeFile == nil)
            #expect(record.access == .internal, "\(name)")
        }
    }

    @Test("both are stored as syntax types, each spelled as declared, and nothing warns", arguments:
        SpelledTypeTests.orders, [true, false])
    func syntaxTypes(names: [String], privateFirst: Bool) throws {
        let built = try SyntaxCouplingHarness.single(Self.source(names, privateFirst: privateFirst)).built()
        let stored = built.report.types.map { Array("\($0.typePath)|\($0.typeFile)".utf8) }

        #expect(Set(stored) == Set([
            names[0] + "|" + Self.file, names[0] + ".Near|" + Self.file, names[1] + "|", names[1] + ".Far|"
        ].map { Array($0.utf8) }))
        #expect(stored.count == 4)
        #expect(built.warnings.isEmpty)
    }

    @Test("two private types of the two spellings both keep their file", arguments: SpelledTypeTests.orders)
    func bothPrivate(names: [String]) {
        let source = names.map { "private struct \($0) {}\n" }.joined()
        let paths = FileScopedTypes.paths(in: Parser.parse(source: source))

        #expect(names.allSatisfy(paths.contains))
        #expect(paths == [names[0], names[1]] && paths != [names[0]] && paths != [names[1]])
    }
}

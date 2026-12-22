//
//  TestSkipFilter.swift
//  SwiftStatsCore
//
//  The tests the coverage run's `--skip <regex>` arguments left out (M5,
//  tests per public function), which link no public function.
//
//  SwiftPM removes an XCTest test when a skip regex, as written, is found
//  anywhere in its specifier, `<module>.<class>/<method>`.
//
//  SwiftPM passes the regexes to Swift Testing, which removes a test when
//  one is found anywhere in the description of its ID,
//  `<module>.<suite types…>/<function>(<labels>)/<file>:<line>:<column>`,
//  with `/` between nested types, or in the ID of a type declared `@Suite`
//  that its ID passes through, `<module>.<suite types…>`
//  (`SwiftTestingIdentity`).
//
//  Every regex is a plain ID regex, as Xcode 27.2's Testing library
//  (version 2403) reads it: a leading `tag:` or `id:` and backticks around
//  it mean nothing of their own, so `tag:slow` skips only a test whose ID
//  holds `tag:slow`. Upstream swift-testing's entry point reads those
//  prefixes, as a regex of tag names and as a plain ID regex, and strips
//  the backticks, so a later Xcode may skip differently.
//
//  Here the module is the test target's module name, the types the test's
//  type path, the labels its parameters' (`_:` for an unlabelled one), the
//  file the test file's name, and the line and column where its `@Test`
//  attribute's name starts, as Swift Testing records them.
//
//  Swift Testing keeps the backticks of a name that isn't a plain
//  identifier, a raw identifier (``LibTests.`Odd Suite`/`two words`()``),
//  and drops those of an escaped keyword or a needless pair (`default()`),
//  so a regex holding a backtick matches only such names. A function
//  named `init`, `self` or `Self` keeps them too, since the `@Test` macro
//  keeps them for a name that can't follow a `.` bare. So does a label
//  written `` `init` ``, `` `self` `` or `` `Self` ``, though written
//  `init`, `self` or `Self` it has none (`SwiftTestingIdentity.labels`).
//
//  The regexes are compiled as `NSRegularExpression`s, as SwiftPM does.
//  Swift Testing compiles them as Swift `Regex`es, whose syntax differs in
//  corners. A regex that doesn't compile skips nothing, since `swift test`
//  would have refused it.
//

import Foundation
import SwiftParser
import SwiftSyntax

/// The tests `swift test --skip <regex>` leaves out.
struct TestSkipFilter {
    /// The regexes as written, which XCTest specifiers and Swift Testing
    /// IDs are both matched with.
    private let expressions: [NSRegularExpression]

    /// The filter of the regexes `patterns`.
    init(patterns: [String]) {
        expressions = patterns.compactMap { try? NSRegularExpression(pattern: $0) }
    }

    /// The identifier a test runner matches skip regexes against, for
    /// `test`, declared by `record` with `signature`; a Swift Testing
    /// test's location and labels are `identity`'s, or `record`'s start and
    /// `signature`'s labels without one.
    static func identifier(
        of test: TestRecord,
        record: FunctionRecord,
        signature: CallSignature?,
        identity: SwiftTestingIdentity?
    ) -> String {
        let module = C99Identifier.moduleName(of: test.module)
        let types = record.typePath.map(TypePathMatch.components(of:)) ?? []
        let name = TestReferences.unescaped(record.name)
        switch test.framework {
        case .xctest:
            return module + "." + types.joined(separator: ".") + "/" + name

        case .swiftTesting:
            let labels = identity?.labels ?? (signature?.parameters ?? []).map { $0.label.map(written(_:)) ?? "_" }
            let file = record.file.split(separator: "/").last.map(String.init) ?? record.file
            let line = identity?.line ?? record.range.start.line
            let column = identity?.column ?? record.range.start.column
            let location = "\(file):\(line):\(column)"
            let function = writtenFunction(name) + "(" + labels.map { $0 + ":" }.joined() + ")"
            return module + "." + (types.map(written(_:)) + [function, location]).joined(separator: "/")
        }
    }

    /// `name`, a type's or a label's, as Swift Testing writes it in an ID:
    /// bare when it is one identifier or keyword, in backticks otherwise.
    static func written(_ name: String) -> String {
        let tokens = Parser.parse(source: name).tokens(viewMode: .sourceAccurate).filter { token in
            token.tokenKind != .endOfFile
        }
        guard tokens.count == 1, let token = tokens.first, token.text == name else {
            return "`" + name + "`"
        }
        switch token.tokenKind {
        case .identifier, .keyword:
            return name

        default:
            return "`" + name + "`"
        }
    }

    /// `name`, a test function's or a label written in backticks, as the
    /// `@Test` macro writes it in an ID:
    /// bare when it may follow a `.` bare (`default`), in backticks
    /// otherwise (`` `two words` ``, `` `init` ``).
    static func writtenFunction(_ name: String) -> String {
        name.isValidSwiftIdentifier(for: .memberAccess) ? name : "`" + name + "`"
    }

    /// Whether one of `expressions` is found anywhere in `text`.
    private static func found(_ expressions: [NSRegularExpression], in text: String) -> Bool {
        let range = NSRange(text.startIndex..., in: text)
        return expressions.contains { $0.firstMatch(in: text, range: range) != nil }
    }

    /// Whether `swift test` leaves out `test`, declared by `record` with
    /// `signature`; `identity` is a Swift Testing test's, and `suites` the
    /// paths of its target's `@Suite` types.
    func skips(
        _ test: TestRecord,
        record: FunctionRecord,
        signature: CallSignature?,
        identity: SwiftTestingIdentity?,
        suites: Set<[String]>
    ) -> Bool {
        let identifier = Self.identifier(of: test, record: record, signature: signature, identity: identity)
        switch test.framework {
        case .xctest:
            return Self.found(expressions, in: identifier)

        case .swiftTesting:
            let module = C99Identifier.moduleName(of: test.module)
            let types = record.typePath.map(TypePathMatch.components(of:)) ?? []
            let around = types.indices.map { Array(types[...$0]) }.filter(suites.contains)
            let suiteIdentifiers = around.map { module + "." + $0.map(Self.written(_:)).joined(separator: "/") }
            return ([identifier] + suiteIdentifiers).contains { Self.found(expressions, in: $0) }
        }
    }
}

//
//  FallingCasesTests.swift
//  SwiftStatsCoreTests
//
//  Which `case`s a `fallthrough` can go on from into another, in the
//  branches of an `#if` too (PRD §7.8, issues 65 and 146).
//

import SwiftParser
@testable import SwiftStatsCore
import SwiftSyntax
import Testing

/// Finding the `case`s that go on into another.
@Suite("Falling cases")
struct FallingCasesTests {
    /// Finds the `case` whose code reads `here`.
    private final class Finder: SyntaxVisitor {
        /// It.
        private(set) var found: SwitchCaseSyntax?

        override func visit(_ node: SwitchCaseSyntax) -> SyntaxVisitorContinueKind {
            found = node.statements.trimmedDescription.hasPrefix("here") ? node : found
            return .visitChildren
        }

        deinit {
            // Nothing to release: the finder holds only a node.
        }
    }

    /// The labels of the `case`s that can go on into the one that reads
    /// `here`, of a `switch` with `cases`.
    private static func into(_ cases: String) throws -> [String] {
        let finder = Finder(viewMode: .sourceAccurate)
        finder.walk(Parser.parse(source: "switch a {\n" + cases + "\n}"))
        return FallingCases.into(try #require(finder.found)).map { found in
            found.label.trimmedDescription.replacingOccurrences(of: "case ", with: "")
                .replacingOccurrences(of: ":", with: "")
        }
    }

    @Test("the cases before go on into one while a fallthrough ends them", arguments: [
        ("case 1: fallthrough\ndefault: here", ["1"]),
        ("case 1: fallthrough\ncase 2: fallthrough\ndefault: here", ["2", "1"]),
        ("case 1: fallthrough\ncase 2: b\ndefault: here", []),
        ("case 1: here\ndefault: b", [])
    ] as [(String, [String])])
    func plain(cases: String, labels: [String]) throws {
        #expect(try Self.into(cases) == labels)
    }

    @Test("those in, before and after an #if do too, whichever of its branches is compiled", arguments: [
        ("#if A\ncase 1: fallthrough\n#endif\ndefault: here", ["1"]),
        ("case 1: fallthrough\n#if A\ncase 2: here\n#endif\ndefault: b", ["1"]),
        ("#if A\ncase 1: fallthrough\ncase 2: here\n#endif\ndefault: b", ["1"]),
        ("case 1: fallthrough\n#if A\ncase 2: fallthrough\n#endif\ndefault: here", ["2", "1"]),
        ("case 1: fallthrough\n#if A\ncase 2: b\n#endif\ndefault: here", ["1"]),
        ("#if A\ncase 1: fallthrough\n#else\ncase 2: fallthrough\n#endif\ndefault: here", ["1", "2"]),
        ("#if A\n#if B\ncase 1: fallthrough\n#endif\n#endif\ndefault: here", ["1"]),
        ("#if A\ncase 1: fallthrough\n#if B\ncase 2: b\n#endif\n#endif\ndefault: here", ["1"]),
        ("case 1: fallthrough\n#if A\ncase 2: b\n#if B\n#endif\n#endif\ndefault: here", ["1"]),
        ("case 1: b\n#if A\ncase 2: here\n#endif\ndefault: b", [])
    ] as [(String, [String])])
    func conditional(cases: String, labels: [String]) throws {
        #expect(try Self.into(cases) == labels)
    }
}

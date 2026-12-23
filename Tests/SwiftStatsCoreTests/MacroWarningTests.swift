//
//  MacroWarningTests.swift
//  SwiftStatsCoreTests
//
//  Warnings the compiler prints twice, in the code a macro was given and
//  again in the macro's expansion (issue 125). The places are those Swift
//  6.4.4 prints for each kind of macro: just after a `#macro(…)` call or
//  the declaration a macro is attached to; at the closing brace of a type a
//  member macro is attached to; or just after the opening brace of a
//  property an accessor macro is attached to.
//

import Foundation
@testable import SwiftStatsCore
import Testing

/// Copies of a warning in macro expansions.
@Suite("Warnings in macro expansions")
struct MacroWarningTests {
    /// A use of a macro whose expansion repeats a warning.
    struct Use: CustomTestStringConvertible {
        /// What it shows.
        let testDescription: String
        /// The macro whose expansion holds the copy.
        let macro: String
        /// The source, `‹` before the code warned of in it and `›` where
        /// the compiler's note says the expansion originates.
        let marked: String

        init(_ description: String, _ macro: String, _ marked: String) {
            testDescription = description
            self.macro = macro
            self.marked = marked
        }
    }

    /// A source file with the places its marks stood at.
    private struct Marked {
        /// The source without its marks.
        let source: String
        /// The place of each `‹`.
        let warned: [SourcePosition]
        /// The place of each `›`.
        let origins: [SourcePosition]

        init(_ text: String) {
            var plain = ""
            var starts: [SourcePosition] = []
            var ends: [SourcePosition] = []
            var (line, column) = (1, 1)
            for character in text {
                if character == "‹" {
                    starts.append(SourcePosition(line: line, column: column))
                } else if character == "›" {
                    ends.append(SourcePosition(line: line, column: column))
                } else {
                    plain.append(character)
                    (line, column) = character == "\n" ? (line + 1, 1) : (line, column + character.utf8.count)
                }
            }
            source = plain
            warned = starts
            origins = ends
        }
    }

    /// The file the sources are in.
    private static let file = "Sources/Lib/Lib.swift"
    /// The ID of the warnings.
    private static let identifier = "availability_deprecated"
    /// The message of the warnings.
    private static let message = "'guess()' is deprecated"

    /// A warning at `position` of `path`.
    private static func warning(
        _ path: String,
        at position: SourcePosition,
        identifier: String? = identifier,
        message: String = message
    ) -> BuildDiagnostic {
        BuildDiagnostic(
            severity: .warning,
            location: .file(BuildPlace(path: path, line: position.line, column: position.column)),
            message: message,
            identifier: identifier,
            group: nil,
            origin: nil
        )
    }

    /// A warning in an expansion of `macro` that originates at `origin` of `path`.
    private static func expanded(
        _ path: String,
        _ macro: String,
        from origin: SourcePosition,
        identifier: String? = identifier,
        message: String = message
    ) -> BuildDiagnostic {
        BuildDiagnostic(
            severity: .warning,
            location: .macro(name: macro, line: 1, column: 32),
            message: message,
            identifier: identifier,
            group: nil,
            origin: BuildPlace(path: path, line: origin.line, column: origin.column)
        )
    }

    /// What the reader makes of `diagnostics`, given the file's path as the
    /// build prints it, for a package whose one file holds `source`.
    private static func read(
        _ source: String,
        changed: Bool = false,
        excluded: Bool = false,
        _ diagnostics: (_ path: String) -> [BuildDiagnostic]
    ) throws -> WarningReader.Read {
        let package = try TemporaryPackage([file: source])
        defer { package.remove() }
        let targets = TargetResolver.resolve(DescribedPackage(name: "Probe", targets: package.targets))
        let root = BuildFixture.realPath(package.root)
        let reader = WarningReader(
            measured: PackageScanner.measure(
                excluded ? [] : targets,
                root: package.root,
                configuration: SwiftStatsConfiguration()
            ),
            targets: targets,
            root: root,
            build: root + "/.swiftstats/index-build",
            changedFiles: changed ? [file] : []
        )
        return reader.read(diagnostics(root + "/" + file))
    }

    /// The places of `read`'s findings.
    private static func places(_ read: WarningReader.Read) -> [SourcePosition] {
        read.findings.flatMap(\.places).map { SourcePosition(line: $0.line ?? 0, column: $0.column ?? 0) }
    }

    @Test("a warning in the code a macro was given and in its expansion is one, where the code is", arguments: uses)
    func copies(use: Use) throws {
        let marked = Marked(use.marked)
        let origin = try #require(marked.origins.first)
        for mark in ["", "\u{FEFF}"] {
            // The compiler counts a byte order mark in the first line's columns.
            let shifted = { (place: SourcePosition) in
                SourcePosition(line: place.line, column: place.column + (place.line == 1 ? mark.utf8.count : 0))
            }
            let read = try Self.read(mark + marked.source) { path in
                [Self.expanded(path, use.macro, from: shifted(origin))]
                    + marked.warned.map { Self.warning(path, at: shifted($0)) }
            }
            #expect(Self.places(read) == marked.warned.map(shifted))
            #expect(read.unmapped == 0 && read.dropped == 0)
        }
    }

    @Test("each warning in the code is kept, and every copy of it goes")
    func severalInOneCall() throws {
        let marked = Marked("func f() { #expect(‹guess() == ‹guess())› }")
        let read = try Self.read(marked.source) { path in
            marked.warned.map { Self.warning(path, at: $0) }
                + [Self.expanded(path, "#expect", from: marked.origins[0])]
                + [Self.expanded(path, "#expect", from: marked.origins[0])]
        }
        #expect(Self.places(read) == marked.warned)
    }

    @Test("a warning only the expansion has stays, at its origin note")
    func onlyInTheExpansion() throws {
        let marked = Marked("func f() { ‹guess(); #expect(‹guess() == 1)›; ‹guess() }")
        let origin = marked.origins[0]
        let outside = [marked.warned[0], marked.warned[2]]
        let read = try Self.read(marked.source) { path in
            outside.map { Self.warning(path, at: $0) } + [
                Self.warning(path, at: marked.warned[1], identifier: "other_id"),
                Self.warning(path, at: marked.warned[1], message: "'other()' is deprecated"),
                Self.expanded(path, "#expect", from: origin)
            ]
        }
        #expect(Self.places(read) == [outside[0], marked.warned[1], marked.warned[1], origin, outside[1]])
    }

    @Test("two calls on a line are told apart")
    func twoCalls() throws {
        let marked = Marked("func f() { #expect(‹guess() == 1)›; #expect(guess() == 2)› }")
        let read = try Self.read(marked.source) { path in
            marked.warned.map { Self.warning(path, at: $0) }
                + marked.origins.map { Self.expanded(path, "#expect", from: $0) }
        }
        #expect(Self.places(read) == [marked.warned[0], marked.origins[1]])
    }

    @Test("a call that ends a declaration with no attribute was given only its arguments", arguments: [
        ("func f() { let a = ‹guess() + #same(1)› }", "#same", false),
        ("struct S { var a = ‹guess() + #same(1)›}", "#same", false),
        ("@MainActor func f() { let a = ‹guess() + #same(1)› }", "#same", false),
        ("@MainActor struct S { func f() { let a = ‹guess() + #same(1)› } }", "#same", false),
        ("@Tracking struct S { var b: Int { let a = ‹guess() + #same(1)›; return a } }", "#same", false),
        ("@Tracking struct S { var b = { let a = ‹guess() + #same(1)›; return a } }", "#same", false),
        ("struct S { @Peer var a = ‹guess() + #same(1)› }", "#same", true),
        ("@Tracking struct S { var a = ‹guess() + #same(1)› }", "#same", true),
        ("struct S { @Peer var a = ‹guess() + #same(1)› }", "@Peer", true)
    ])
    func callEndingDeclaration(source: String, macro: String, isCopy: Bool) throws {
        let marked = Marked(source)
        let origin = marked.origins[0]
        let read = try Self.read(marked.source) { path in
            [Self.warning(path, at: marked.warned[0]), Self.expanded(path, macro, from: origin)]
        }
        #expect(Self.places(read) == (isCopy ? marked.warned : marked.warned + [origin]))
    }

    @Test("a macro on a type's last member was given that member, unless the type may have one too", arguments: [
        ("struct S { var a = ‹guess(); @Own var b = 1›}", false),
        ("struct S {\n    var a = ‹guess()\n    @Own var b = 1›}", false),
        ("struct S { var a = ‹guess(); struct In { @Own var b = 1›}}", false),
        ("struct S { @Own var b = ‹guess()›}", true),
        ("@Member struct S { var a = ‹guess(); @Own var b = 1›}", true)
    ])
    func lastMember(source: String, isCopy: Bool) throws {
        let marked = Marked(source)
        let origin = marked.origins[0]
        let read = try Self.read(marked.source) { path in
            [Self.warning(path, at: marked.warned[0]), Self.expanded(path, "@Own", from: origin)]
        }
        #expect(Self.places(read) == (isCopy ? marked.warned : marked.warned + [origin]))
    }

    @Test("a macro that adds an accessor was given only its property")
    func accessorOfOneProperty() throws {
        let marked = Marked("struct S { var a = ‹guess(); @Acc var b: Int {› get { 1 } }; var c = ‹guess() }")
        let read = try Self.read(marked.source) { path in
            marked.warned.map { Self.warning(path, at: $0) } + [Self.expanded(path, "@Acc", from: marked.origins[0])]
        }
        #expect(Self.places(read) == [marked.warned[0], marked.origins[0], marked.warned[1]])
    }

    @Test("a warning without an ID is compared by its message alone")
    func withoutIdentifier() throws {
        let marked = Marked("func f() { #expect(‹guess() == 1)› }")
        let read = try Self.read(marked.source) { path in
            [
                Self.warning(path, at: marked.warned[0], identifier: nil),
                Self.expanded(path, "#expect", from: marked.origins[0], identifier: nil),
                Self.expanded(path, "#expect", from: marked.origins[0], identifier: nil, message: "another")
            ]
        }
        #expect(read.findings.map(\.message) == [Self.message, "another"])
    }

    @Test("a copy doesn't hide a different warning of the same expansion with its ID")
    func differentMessage() throws {
        let marked = Marked("func f() { #expect(‹guess() == 1)› }")
        let read = try Self.read(marked.source) { path in
            [
                Self.expanded(path, "#expect", from: marked.origins[0]),
                Self.expanded(path, "#expect", from: marked.origins[0], message: "'made()' is deprecated"),
                Self.warning(path, at: marked.warned[0])
            ]
        }
        #expect(read.findings.map(\.message) == [Self.message, "'made()' is deprecated"])
    }

    @Test("a place that ends no code a macro was given, or is outside the file, keeps the warning")
    func unknownOrigins() throws {
        let marked = Marked("func f() { #expect(‹guess() ›== 1) }")
        let origins = marked.origins + [
            SourcePosition(line: 1, column: 500),
            SourcePosition(line: 90, column: 1),
            SourcePosition(line: 0, column: 0)
        ]
        let read = try Self.read(marked.source) { path in
            [Self.warning(path, at: marked.warned[0])] + origins.map { Self.expanded(path, "#expect", from: $0) }
        }
        #expect(read.findings.count == origins.count + 1)
    }

    @Test("a file the scan left out is read for its copies")
    func excludedFile() throws {
        let marked = Marked("func f() { #expect(‹guess() == 1)› }")
        let read = try Self.read(marked.source, excluded: true) { path in
            [Self.warning(path, at: marked.warned[0]), Self.expanded(path, "#expect", from: marked.origins[0])]
        }
        #expect(Self.places(read) == marked.warned)
    }

    @Test("in a file that changed during the scan, or that isn't there, nothing is a copy")
    func unreadable() throws {
        let marked = Marked("func f() { #expect(‹guess() == 1)› }")
        let both = { (path: String) in
            [Self.warning(path, at: marked.warned[0]), Self.expanded(path, "#expect", from: marked.origins[0])]
        }
        let changed = try Self.read(marked.source, changed: true, both)
        #expect(changed.findings.isEmpty && changed.unmapped == 2)
        let missing = try Self.read(marked.source) { path in both(path + ".other.swift") }
        #expect(missing.findings.count == 2)
    }
}

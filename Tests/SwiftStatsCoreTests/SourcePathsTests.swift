//
//  SourcePathsTests.swift
//  SwiftStatsCoreTests
//
//  `SourcePaths` over a root whose sources are reached through linked
//  directories (M7): one real path under several spellings maps to the
//  spelling in the target asked for, else the first in code point order;
//  a fallback counts only at a real path no source resolves to; and a
//  path is made relative to the root only when it names something below
//  the root. P1.1 maps every entry with no target and one spelling for
//  each file, so it reaches none of these.
//

import Foundation
@testable import SwiftStatsCore
import Testing

/// Source paths reached through linked directories.
@Suite("Source paths")
struct SourcePathsTests {
    /// A temporary root holding `files` under `Real/`, with each of
    /// `links` a directory link to `Real`, so `<link>/<file>` resolves to
    /// `Real/<file>`.
    private struct LinkedRoot {
        /// The temporary package holding the root.
        let package: TemporaryPackage
        /// The root's real path.
        let root: String

        /// The root holding `files` (names under `Real/`) and `links`.
        init(files: [String], links: [String]) throws {
            let contents = Dictionary(uniqueKeysWithValues: files.map { ("Real/" + $0, "struct Probe {}\n") })
            package = try TemporaryPackage(contents, targets: [])
            for link in links {
                try FileManager.default.createSymbolicLink(
                    atPath: package.root.appendingPathComponent(link).path,
                    withDestinationPath: "Real"
                )
            }
            root = WorkCopyHarness.realPath(package.root)
        }
    }

    /// The real files and the linked directories in the spelling-order
    /// example: six of each, so a sort that kept its input's order (a
    /// `Set`'s, which changes from process to process) would still give
    /// the first spelling of all six files with chance 1 in 6^6, 46,656.
    private static let spellingCount = 6

    @Test("a fallback spelling counts only at a real path no source resolves to")
    func fallbackBehindSource() throws {
        let linked = try LinkedRoot(files: ["X.swift"], links: ["A", "B"])
        defer { linked.package.remove() }
        let paths = SourcePaths(
            root: linked.root,
            sources: [SourcePaths.Source(path: "A/X.swift", target: "A")],
            fallback: [SourcePaths.Source(path: "B/X.swift", target: "B")]
        )

        #expect(paths.source(at: linked.root + "/Real/X.swift", in: "B") == "A/X.swift")
        #expect(paths.packagePath(of: linked.root + "/B/X.swift", in: "B") == "A/X.swift")
    }

    @Test("one real path reached under two spellings maps to the spelling in the target asked for")
    func spellingInTarget() throws {
        let linked = try LinkedRoot(files: ["X.swift"], links: ["A", "B"])
        defer { linked.package.remove() }
        let paths = SourcePaths(
            root: linked.root,
            sources: [
                SourcePaths.Source(path: "A/X.swift", target: "A"),
                SourcePaths.Source(path: "B/X.swift", target: "B")
            ]
        )

        #expect(paths.source(at: linked.root + "/Real/X.swift", in: "B") == "B/X.swift")
        #expect(paths.source(at: linked.root + "/Real/X.swift", in: "A") == "A/X.swift")
    }

    @Test("""
        a real path reached under several spellings, none in the target asked for, maps to the first in code point \
        order
        """)
    func firstSpelling() throws {
        let indices = 0 ..< Self.spellingCount
        let files = indices.map { "F\($0).swift" }
        let links = indices.map { "L\($0)" }
        let linked = try LinkedRoot(files: files, links: links)
        defer { linked.package.remove() }
        let sources = files.flatMap { file in
            indices.map { SourcePaths.Source(path: "L\($0)/" + file, target: "T\($0)") }
        }
        let paths = SourcePaths(root: linked.root, sources: sources)

        for file in files {
            #expect(paths.source(at: linked.root + "/Real/" + file, in: nil) == "L0/" + file)
            #expect(paths.source(at: linked.root + "/Real/" + file, in: "Z") == "L0/" + file)
        }
    }

    @Test("""
        the first spelling is first by code point, not in `String` order, whatever order the sources come in
        """)
    func firstSpellingByCodePoint() throws {
        // `String <` reads "e\u{301}z" as "\u{E9}z", after "\u{E9}"; code
        // point order puts it first, since U+0065 comes before U+00E9.
        let links = ["\u{E9}", "e\u{301}z"]
        let linked = try LinkedRoot(files: ["X.swift"], links: links)
        defer { linked.package.remove() }

        for listed in [links, links.reversed()] {
            let sources = listed.map { SourcePaths.Source(path: $0 + "/X.swift", target: "T" + $0) }
            let paths = SourcePaths(root: linked.root, sources: sources)

            let first = paths.source(at: linked.root + "/Real/X.swift", in: nil)
            #expect(first.map { Array($0.utf8) } == Array("e\u{301}z/X.swift".utf8))
        }
    }

    @Test("the root itself is no path in the package; a file below it is")
    func rootIsNoPath() throws {
        let linked = try LinkedRoot(files: ["X.swift"], links: [])
        defer { linked.package.remove() }
        let paths = SourcePaths(root: linked.root, sources: [])

        #expect(paths.packagePath(of: linked.root + "/", in: nil) == nil)
        #expect(paths.packagePath(of: linked.root, in: nil) == nil)
        #expect(paths.packagePath(of: linked.root + "/Real/X.swift", in: nil) == "Real/X.swift")
    }
}

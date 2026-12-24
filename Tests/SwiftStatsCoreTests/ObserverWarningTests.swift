//
//  ObserverWarningTests.swift
//  SwiftStatsCoreTests
//
//  Warnings in code a macro repeats under a `#sourceLocation`, as
//  `@Observable` does with the bodies of `willSet` and `didSet` (issue 138):
//  the compiler prints them under a short name of the file, at the
//  expansion's columns and at lines that can be wrong. The Observers
//  fixture holds a file (as text, so it doesn't join the sources other
//  tests read) and what Swift 6.4.4 printed for a package of it, without
//  the timing lines.
//

import Foundation
@testable import SwiftStatsCore
import Testing

/// Warnings in the observers of an `@Observable` class.
@Suite("Warnings in observers")
struct ObserverWarningTests {
    /// The package's root, and the fixture's and the samples' one file.
    private static let root = "/pkg"
    private static let file = "Sources/Shop/Till.swift"
    /// Where the fixture's file has code the compiler warns of.
    private static let warned = [
        "14:13", "17:13", "18:17", "21:32", "21:40", "21:44", "21:66", "24:28", "24:43", "24:50", "25:13", "30:19",
        "30:27", "33:34", "34:13", "38:9", "39:16", "42:4", "48:13", "49:13", "50:13", "51:13", "52:13", "53:13",
        "54:13", "60:13", "62:13", "63:17", "68:57", "72:52", "73:30", "73:37", "73:54", "73:61", "75:19",
        "75:27", "76:18", "76:26", "80:28", "84:32", "84:60", "86:34", "87:43", "93:15"
    ]
    /// A class with an observer whose statements share a line.
    private static let source = """
        @Observable class Till {
            var coins = 0 { didSet { count(); sort() } }
        }
        """
    /// What the compiler prints of the second statement.
    private static let printed = """
        Shop/Till.swift:3:9: warning: result unused [some_id]
        `- /pkg/Sources/Shop/Till.swift:2:49: note: expanded code originates here
        2 |     var coins = 0 { didSet { count(); sort() } }
          +--- macro expansion @ObservationTracked ---
          |3 |     didSet {
          |4 |         #sourceLocation(file: "Shop/Till.swift", line: 2)
          |5 |         count();
          |6 |         sort()
          | |         `- warning: result unused [some_id]
          |7 |         #sourceLocation()
          +-------------------------------------------
        """

    /// What a report lists of a build's standard error `output`, for the
    /// package whose one file holds `source`.
    private static func read(_ output: String, source: String, changed: Bool = false) throws -> WarningReader.Read {
        let measured = PackageScanner.measure(
            [],
            root: URL(fileURLWithPath: root),
            configuration: SwiftStatsConfiguration()
        )
        var reader = WarningReader(
            measured: measured,
            targets: [],
            root: root,
            build: root + "/.swiftstats/index-build",
            changedFiles: changed ? [file] : []
        )
        reader.parsed = [try #require(SourceDecoding.parsedFile(Data(source.utf8), path: file))]
        return reader.read(BuildOutputReader.read(stderr: Data(output.utf8), log: Data()).diagnostics)
    }

    /// The places of `read`'s findings, `<line>:<column>`, all in the one
    /// file.
    private static func places(_ read: WarningReader.Read) -> [String] {
        read.findings.flatMap(\.places).map { place in
            (place.file == file ? "" : place.file + ":") + "\(place.line ?? 0):\(place.column ?? 0)"
        }
    }

    @Test("every warning Swift 6.4.4 prints of a class with observers is at the code it is about")
    func recorded() throws {
        let fixture = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Fixtures/Observers")
        let till = try String(contentsOf: fixture.appendingPathComponent("Till.swift.txt"), encoding: .utf8)
        let output = try String(contentsOf: fixture.appendingPathComponent("build.stderr"), encoding: .utf8)
            .replacingOccurrences(of: "@ROOT@", with: Self.root)

        let read = try Self.read(output, source: till)

        #expect(Self.places(read) == Self.warned)
        #expect(read.dropped == 1, "the one under a `#sourceLocation` written by hand, which no note places")
        #expect(read.unmapped == 0)
        // Each is at the start of what its message names.
        let lines = till.split(separator: "\n", omittingEmptySubsequences: false)
        let names = ["use", "guess", "old", "spare", "text"]
        for place in read.findings.flatMap(\.places) {
            let line = lines[try #require(place.line) - 1].utf8.dropFirst(try #require(place.column) - 1)
            #expect(names.contains { line.starts(with: $0.utf8) }, "\(place)")
        }
    }

    @Test("a warning whose picture shows no code of the source is at the note's place", arguments: [
        ("sort()", "sorted()"),
        ("| |         `- warning: result unused [some_id]", "| |"),
        ("+--- macro expansion @ObservationTracked ---", "")
    ])
    func notFound(shown: String, instead: String) throws {
        let output = Self.printed.replacingOccurrences(of: shown, with: instead)
        #expect(output != Self.printed)
        #expect(Self.places(try Self.read(output, source: Self.source)) == ["2:49"])
    }

    @Test("code whose lines around it aren't the source's is found by its own line")
    func ownLine() throws {
        let output = Self.printed.replacingOccurrences(of: "count();", with: "recount();")
        #expect(Self.places(try Self.read(output, source: Self.source)) == ["2:39"])
    }

    @Test("a comment after the property isn't its code")
    func comment() throws {
        let commented = Self.source.replacingOccurrences(of: "sort() } }", with: "sort() } } // sort()")
        #expect(Self.places(try Self.read(Self.printed, source: commented)) == ["2:39"])
    }

    @Test("a copy of the code in a comment isn't it, though it is nearer the line printed")
    func commentedOut() throws {
        let copied = Self.source.replacingOccurrences(of: "sort() } }", with: "sort()\n    /* count(); sort() */ } }")
        let output = Self.printed.replacingOccurrences(of: "2:49: note", with: "3:30: note")
        #expect(Self.places(try Self.read(output, source: copied)) == ["2:39"])
    }

    @Test("two warnings printed at one place, on two lines of the expansion, are two")
    func onePlace() throws {
        let twice = """
            @Observable class Till {
                var coins = 0 { willSet { sort() } didSet { sort() } }
            }
            """
        let output = [5, 10].map { row in
            """
            Shop/Till.swift:2:9: warning: result unused [some_id]
            `- /pkg/Sources/Shop/Till.swift:2:59: note: expanded code originates here
            2 |     var coins = 0 { willSet { sort() } didSet { sort() } }
              +--- macro expansion @ObservationTracked ---
              |\(row) |         sort()
              |   |         `- warning: result unused [some_id]
              +-------------------------------------------
            """
        }
        #expect(Self.places(try Self.read(output.joined(separator: "\n\n"), source: twice)) == ["2:31", "2:49"])
        #expect(Self.places(try Self.read(output[0] + "\n\n" + output[0], source: twice)).count == 1)
    }

    @Test("a line in the picture that shows no code doesn't end it", arguments: [
        "  :",
        "1 | @Observable class Till {\n  |                   `- note: 'Till' is\nnot sendable\n  :",
        "compiling Bag.swift",
        "1 | let log = \"/pkg/A.swift:1:2: warning: odd\""
    ])
    func otherLines(row: String) throws {
        let output = Self.printed.replacingOccurrences(of: "2 |     var", with: row + "\n2 |     var")
        #expect(Self.places(try Self.read(output, source: Self.source)) == ["2:39"])
    }

    @Test("lines before a gap in the picture aren't next to those after it")
    func gap() throws {
        let long = """
            @Observable class Till {
                var coins = 0 { didSet {
                    begin()
                    // one
                    // two
                    count()
                    sort()
                    count()
                    done()
                } }
            }
            """
        let output = """
            Shop/Till.swift:9:9: warning: result unused [some_id]
            `- /pkg/Sources/Shop/Till.swift:10:8: note: expanded code originates here
            10 |     } }
               +--- macro expansion @ObservationTracked ---
               | 5 |         begin()
               |   |         `- note: begun here
               |   :
               | 9 |         // two
               |10 |         count()
               |   |         `- warning: result unused [some_id]
               |11 |         sort()
               |   :
               |15 |         #sourceLocation()
               +-------------------------------------------
            """
        #expect(Self.places(try Self.read(output, source: long)) == ["6:9"])
    }

    @Test("a copy whose picture another job's output broke is still the same warning")
    func brokenCopy() throws {
        let broken = Self.printed.replacingOccurrences(of: "  |5 |", with: "\n  |5 |")
        #expect(Self.places(try Self.read(broken, source: Self.source)) == ["2:49"])
        #expect(Self.places(try Self.read(broken + "\n\n" + Self.printed, source: Self.source)) == ["2:39"])
    }

    @Test("in a file that changed during the scan it is unmapped, and in a dependency it is dropped")
    func elsewhere() throws {
        let changed = try Self.read(Self.printed, source: Self.source, changed: true)
        let checkout = "/pkg/.swiftstats/index-build/checkouts"
        let dependency = try Self.read(
            Self.printed.replacingOccurrences(of: "/pkg/Sources", with: checkout),
            source: Self.source
        )
        #expect(changed.findings.isEmpty && changed.dropped == 0 && changed.unmapped == 1)
        #expect(dependency.findings.isEmpty && dependency.dropped == 1 && dependency.unmapped == 0)
    }
}

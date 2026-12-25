import PropertyBased
@testable import SwiftStatsCore
import Testing

/// What the build-output generator draws (design D14): from a fixed seed,
/// a thousand outputs reach each shape a build-output property reads, and
/// each antecedent it conditions on, an exact number of times, counted per
/// output (a property's chance per run). The rules from before step 7's
/// fixes (`current`, which no property draws since step 7c) never draw
/// B10's, B23's or B24's shapes; the decided rules, which every property
/// draws, draw each. No line ends in a carriage return, so CRLF goes only
/// where the reader drops just the CR, and no file passes the line cap.
/// The counts hold under this engine's generator code and this standard
/// library; a change to either redraws them.
@Suite("Build output generator")
struct BuildOutputGenTests {
    /// The outputs each count draws.
    static let draws = 1_000
    /// The attempts allowed per draw: only scalar fragments reject a value
    /// (a surrogate), so a few are always enough at this seed, and a filter
    /// added later that rejects more fails here instead of hanging.
    static let attempts = 10
    /// The fixed seed every meta-test draws from.
    static let seeded = Xoshiro(seed: (1, 2, 3, 4))

    /// What `counts(.current)` draws: the rules from before step 7's fixes.
    static let currentCounts: [String: Int] = [
        "CRLF": 892,
        "a bar in a message line": 655,
        "a blank line not of spaces ending a message before a plain line": 380,
        "a footnote ending a message with no ID": 262,
        "a function body's times to sum": 264,
        "a macro diagnostic before a near-miss origin": 197,
        "a macro diagnostic before a padded origin": 101,
        "a message line ending in white space": 317,
        "a message read past a blank line": 174,
        "a message read past a suffix before a blank line": 74,
        "a message read past the limit": 14,
        "a message taking a line ending in > not led by [#": 145,
        "a message taking a line led by [# alone": 138,
        "a message taking a line led by [# and ending in >": 146,
        "a message taking a line led by [# and holding ]: < with no closing >": 145,
        "a message taking a line led by other digits and a bar": 318,
        "a message with no ID taking a line": 546,
        "a refused timing line right after a message's line": 15,
        "a suffix left past a blank line for want of a picture": 335,
        "an empty line ending a message before a plain line": 203,
        "at the line cap": 29,
        "crosses the continuation limit": 108,
        "decoy place": 70,
        "diagnostic in the log": 828,
        "diagnostic repeated across files": 185,
        "diagnostic repeated within a file": 2,
        "empty declaration": 285,
        "empty message": 96,
        "empty standard error": 98,
        "escaped": 808,
        "fully stated": 820,
        "inner suffix": 275,
        "inserted blank": 112,
        "inserted stop": 180,
        "invalid UTF-8": 41,
        "lone CR": 751,
        "macro origin": 369,
        "near header": 388,
        "near origin": 259,
        "no suffix": 879,
        "padded origin": 132,
        "prepend": 472,
        "reads as continuation": 739,
        "reads as diagnostic": 945,
        "reads as entry": 667,
        "reads as ignored": 901,
        "reads as other warning": 236,
        "reads as skipped": 927,
        "reads as unparsed timing": 463,
        "reads as unstated": 180,
        "recorded": 279,
        "surplus": 274,
        "truncated escape": 306,
        "unknown place": 368,
        "unterminated": 319
    ]

    /// What `counts(.decided)` draws: the rules every property draws.
    static let decidedCounts: [String: Int] = [
        "B10 shape": 240,
        "B23 shape": 540,
        "B24 shape": 173,
        "CRLF": 897,
        "a bar in a message line": 646,
        "a blank line not of spaces ending a message before a plain line": 375,
        "a footnote ending a message with no ID": 248,
        "a function body's times to sum": 249,
        "a macro diagnostic before a near-miss origin": 187,
        "a macro diagnostic before a padded origin": 100,
        "a message line ending in white space": 301,
        "a message read past a blank line": 153,
        "a message read past a suffix before a blank line": 67,
        "a message read past the limit": 13,
        "a message taking a line ending in > not led by [#": 151,
        "a message taking a line led by [# alone": 164,
        "a message taking a line led by [# and ending in >": 131,
        "a message taking a line led by [# and holding ]: < with no closing >": 121,
        "a message taking a line led by other digits and a bar": 341,
        "a message with no ID taking a line": 639,
        "a refused timing line right after a message's line": 209,
        "a suffix left past a blank line for want of a picture": 348,
        "an empty line ending a message before a plain line": 199,
        "at the line cap": 32,
        "crosses the continuation limit": 95,
        "decoy place": 67,
        "diagnostic in the log": 818,
        "diagnostic repeated across files": 150,
        "empty declaration": 303,
        "empty message": 95,
        "empty standard error": 95,
        "escaped": 820,
        "fully stated": 789,
        "inner suffix": 227,
        "inserted stop": 168,
        "invalid UTF-8": 35,
        "lone CR": 746,
        "macro origin": 384,
        "near header": 347,
        "near origin": 246,
        "no suffix": 895,
        "padded origin": 130,
        "prepend": 713,
        "reads as continuation": 777,
        "reads as diagnostic": 951,
        "reads as entry": 696,
        "reads as ignored": 915,
        "reads as other warning": 210,
        "reads as skipped": 886,
        "reads as unparsed timing": 566,
        "reads as unstated": 211,
        "recorded": 271,
        "surplus": 244,
        "truncated escape": 286,
        "unknown place": 388,
        "unterminated": 304
    ]

    /// The shapes counted when either file has them: P1.5's antecedents.
    static let fileShapes: [(label: String, holds: @Sendable ([GeneratedBuildLine]) -> Bool)] = [
        ("a message with no ID taking a line", BuildOutputGen.takesUnidentified),
        ("a blank line not of spaces ending a message before a plain line", BuildOutputGen.endsAtOtherBlank),
        ("a macro diagnostic before a near-miss origin", { BuildOutputGen.macroBefore(.nearOrigin, in: $0) }),
        ("a macro diagnostic before a padded origin", { BuildOutputGen.macroBefore(.paddedOrigin, in: $0) }),
        ("a bar in a message line", BuildOutputGen.barInMessage),
        ("a message taking a line led by other digits and a bar", BuildOutputGen.takesNonASCIIGutter),
        ("a message line ending in white space", BuildOutputGen.endsInWhiteSpace),
        (BuildOutputPBT.emptyLine, BuildOutputGen.endsAtEmptyLine),
        (BuildOutputPBT.footnoteEnd, BuildOutputGen.endsAtFootnote),
        (BuildOutputPBT.readPastBlank, BuildOutputGen.readsPastBlank),
        (BuildOutputPBT.readPastLimit, BuildOutputGen.readsPastLimit),
        (BuildOutputPBT.readPastSuffix, BuildOutputGen.readsPastSuffix),
        (BuildOutputPBT.suffixLeft, BuildOutputGen.leavesSuffix)
    ] + BuildOutputGen.NearFootnote.allCases.map { form in
        (form.label, { BuildOutputGen.takesNearFootnote(form, in: $0) })
    }

    /// What `output` has: each trait any line has, each kind of reading,
    /// and whether its diagnostics are stated, one is in both files (the
    /// reader keeps it once), one repeats within a file, two function
    /// bodies at one place have times to sum, a refused timing line comes
    /// right after a header or a line its message took (P1.2's antecedent),
    /// a message with no ID takes a line, a blank line that isn't spaces
    /// ends a message before a plain line, a message is read past a blank
    /// line or the limit to its ID, or past a suffix before a blank line, or
    /// leaves one for want of a picture, a macro diagnostic comes before
    /// a near-miss or a padded origin note, a message line holds a bar or
    /// ends in white space, and a message takes a line led by other digits
    /// and a bar (P1.5's), a file is empty or at
    /// the line cap, and a line ends in a carriage return (never
    /// expected).
    static func labels(of output: GeneratedBuildOutput) -> [String] {
        let readings = Set(output.lines.map { reading(of: $0.reading) })
        let stderrDiagnostics = diagnostics(in: output.stderrLines)
        let logDiagnostics = diagnostics(in: output.logLines)
        var shapes: [String] = []
        if output.expected != nil {
            shapes.append("fully stated")
            if Set(stderrDiagnostics).isDisjoint(with: Set(logDiagnostics)) == false {
                shapes.append("diagnostic repeated across files")
            }
            if [stderrDiagnostics, logDiagnostics].contains(where: { Set($0).count < $0.count }) {
                shapes.append("diagnostic repeated within a file")
            }
        }
        if output.stderrLines.isEmpty {
            shapes.append("empty standard error")
        }
        if BuildOutputGen.repeatsBody(output.entries) {
            shapes.append("a function body's times to sum")
        }
        if BuildOutputGen.refusesInMessage(output.stderrLines) {
            shapes.append("a refused timing line right after a message's line")
        }
        let files = [output.stderrLines, output.logLines]
        shapes += fileShapes.filter { files.contains(where: $0.holds) }.map(\.label)
        if output.logLines.contains(where: { reading(of: $0.reading) == "diagnostic" }) {
            shapes.append("diagnostic in the log")
        }
        if max(output.stderrLines.count, output.logLines.count) == BuildOutputInterpreter.lineCap {
            shapes.append("at the line cap")
        }
        if output.lines.contains(where: { $0.written.last == UInt8(ascii: "\r") }) {
            shapes.append("a line ends in a carriage return")
        }
        return output.traits.map(\.rawValue) + readings.map { "reads as \($0)" } + shapes
    }

    /// How often each label comes up over `draws` outputs under `rules`,
    /// starting from `seeded`, and the most lines any file had.
    static func counts(_ rules: BuildOutputGen.Rules) throws -> (labels: [String: Int], longest: Int) {
        var random = seeded
        var counts: [String: Int] = [:]
        var longest = 0
        let generator = BuildOutputGen.output(rules)
        for _ in 0..<draws {
            let output = try generator.run(using: &random, limit: attempts)
            longest = max(longest, output.stderrLines.count, output.logLines.count)
            for label in labels(of: output) {
                counts[label, default: 0] += 1
            }
        }
        return (counts, longest)
    }

    /// How often, over `draws` outputs under the decided rules starting
    /// from `seeded`, the entries P1.1 moves into its package reach each
    /// placement it requires (`BuildOutputPBT.placements`), its entries as
    /// read lie under the root in a file the package doesn't hold and
    /// outside the root (`BuildOutputPBT.asReadPlaces`), and a line P1.7
    /// ends with CRLF ended with a line feed (`lineFeedChanged`): the
    /// antecedents those properties count per run.
    static func readingCounts(library: TimingFigureTests.Library) throws -> [String: Int] {
        var random = seeded
        let tally = AntecedentTally()
        let generator = BuildOutputGen.output(.decided)
        for _ in 0..<draws {
            let output = try generator.run(using: &random, limit: attempts)
            let read = BuildOutputReader.read(stderr: output.stderr, log: output.log)
            BuildOutputPBT.tally(library.mapper.map(BuildOutputPBT.moved(read.entries, into: library.root)), in: tally)
            let rooted = BuildOutputPBT.rooted(read.entries, at: library.root)
            BuildOutputPBT.tallyAsRead(rooted, root: library.root, in: tally)
            if output.lines.contains(where: { $0.lineBreak == "\n" }) {
                tally.fire(BuildOutputPBT.lineFeedChanged)
            }
        }
        let labels = BuildOutputPBT.placements + BuildOutputPBT.asReadPlaces + [BuildOutputPBT.lineFeedChanged]
        return Dictionary(uniqueKeysWithValues: labels.map { ($0, tally.count($0)) })
    }

    @Test("the rules from before step 7's fixes draw none of B10's, B23's or B24's shapes")
    func currentRules() throws {
        let counts = try Self.counts(.current)

        #expect(counts.labels == Self.currentCounts)
        #expect(counts.longest <= BuildOutputInterpreter.lineCap)
    }

    @Test("the decided rules reach every shape a property reads, B10's, B23's and B24's among them")
    func decidedRules() throws {
        let counts = try Self.counts(.decided)

        #expect(counts.labels == Self.decidedCounts)
        #expect(counts.longest <= BuildOutputInterpreter.lineCap)
    }

    @Test("the decided rules' outputs reach each place P1.1 requires, moved and as read, and a line feed P1.7 changes")
    func readingAntecedents() throws {
        guard let library = try BuildOutputPBT.library() else {
            return
        }
        defer { library.package.remove() }
        let counts = try Self.readingCounts(library: library)

        #expect(
            counts == [
                "a line feed made CRLF": 977,
                "a synthesized entry": 196,
                "an entry as read outside the root": 572,
                "an entry as read under the root, in a file the package doesn't hold": 233,
                "an entry on a record": 396,
                "an entry on a type or the file": 463
            ]
        )
    }
}

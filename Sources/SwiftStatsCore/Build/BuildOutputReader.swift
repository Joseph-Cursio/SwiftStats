//
//  BuildOutputReader.swift
//  SwiftStatsCore
//
//  Reads the T1 build's output (M7, design §6.1): its standard error, which
//  holds the type-check timing lines and the diagnostics, and its standard
//  output, the `-v` task log, read only for diagnostics. Each line loses
//  its ANSI and OSC-8 escapes first (`BuildLineEscapes`, counted), then is
//  read by `BuildLineGrammar`, first that matches: a timing line (standard
//  error only; one holding `ms<TAB>` that doesn't read is counted); a
//  source excerpt, box or decorated line, which is skipped; a diagnostic's
//  first line. The picture the compiler prints after a diagnostic repeats
//  its whole message, so the lines that follow both its first line and the
//  picture's row that repeats that line are its message, whatever they hold
//  (`echo`). The message of one with no such picture takes the lines after
//  it that can't be anything else (a line holding `ms<TAB>` is never one,
//  so a refused timing line ends the message, and on the standard error is
//  counted), at most 20, up to the last of them after which the joined text
//  ends with an ID or a group (all of them when none does), which are read
//  from that end (`DiagnosticText`), so a quoted source line ending
//  ` [word]` doesn't end it early. When none of them does, the message may
//  quote a blank line or more than 20 lines of source, so it is read on,
//  past blank lines, to a picture, and takes the lines up to there when the
//  last of them ends with an ID or a group (`lateEnd`). A macro
//  diagnostic's place is the origin note on the line after its message, and
//  one that a `#sourceLocation` in the expansion places in a file has the
//  note too, its code read from the picture after it (`ExpansionExcerpt`). A
//  line starting `warning: ` that is none of these (Swift Build's summary
//  form, a manifest command `-v` prints as a warning, SwiftPM's own package
//  warnings) is counted; every other line is ignored. The two files'
//  diagnostics are kept once each, standard error first.
//

import Foundation

/// Reads the T1 build's standard error and task log.
enum BuildOutputReader {
    /// What one file's lines hold.
    private struct FileLines {
        /// The timing entries, in order.
        var entries: [TimingEntry] = []
        /// The diagnostics, in order, duplicates included.
        var diagnostics: [BuildDiagnostic] = []
        /// Lines that held an escape sequence.
        var escaped = 0
        /// Lines holding `ms<TAB>` that state no entry.
        var unparsed = 0
        /// Lines starting `warning: ` that aren't diagnostics.
        var otherWarnings = 0
    }

    /// The lines of a message after its first.
    private struct MessageLines {
        /// How many there are.
        let taken: Int
        /// The lines of its picture that repeat them.
        var repeated = 0..<0
    }

    /// How many lines can continue a diagnostic's message that doesn't end
    /// with an ID or a group.
    static let continuationLimit = 20
    /// How many lines a message read on to its picture (`lateEnd`) can take
    /// after its first. Assumed: more than a quoted call has, and few enough
    /// that a warning with no ID can't take a line from far down the log.
    static let lateEndLimit = 200
    /// How many lines after a diagnostic's first its picture's row that
    /// repeats it is looked for in. Assumed: more than two of the longest
    /// call anyone quotes, and few enough to look through for each
    /// diagnostic that has no picture.
    static let echoLimit = 1_000
    /// What a line Swift Build prints as a warning but isn't a diagnostic
    /// starts with, as scalars: a combining mark after its space doesn't
    /// hide it (decided U13).
    static let warningPrefix = "warning: ".unicodeScalars
    /// The UTF-8 newline byte.
    private static let newline = UInt8(ascii: "\n")
    /// The UTF-8 carriage return byte.
    private static let carriageReturn = UInt8(ascii: "\r")

    /// The output of a build whose standard error is `stderr` and whose
    /// standard output is `log`.
    static func read(stderr: Data, log: Data) -> BuildOutput {
        let errors = read(lines(of: stderr), timings: true)
        let tasks = read(lines(of: log), timings: false)
        var seen = Set<BuildDiagnostic>()
        let diagnostics = (errors.diagnostics + tasks.diagnostics).filter { seen.insert($0).inserted }
        return BuildOutput(
            entries: errors.entries,
            diagnostics: diagnostics,
            escapedLines: errors.escaped + tasks.escaped,
            unparsedTimingLines: errors.unparsed,
            otherWarningLines: errors.otherWarnings + tasks.otherWarnings
        )
    }

    /// The lines of `data`, a final newline ending the last one, each
    /// without a trailing carriage return; a line that isn't UTF-8 is read
    /// as Latin-1.
    private static func lines(of data: Data) -> [String] {
        var lines = data.split(separator: newline, omittingEmptySubsequences: false)
        if lines.last?.isEmpty == true {
            lines.removeLast()
        }
        return lines.map { line in
            let bytes = line.last == carriageReturn ? line.dropLast() : line
            return String(bytes: bytes, encoding: .utf8) ?? String(bytes: bytes, encoding: .isoLatin1) ?? ""
        }
    }

    /// What `raw` holds, its timing lines read when `timings`.
    private static func read(_ raw: [String], timings: Bool) -> FileLines {
        var file = FileLines()
        let lines = raw.map { line in
            let stripped = BuildLineEscapes.strip(line)
            if stripped.escaped {
                file.escaped += 1
            }
            return stripped.text
        }
        var index = 0
        var repeated = 0..<0
        while index < lines.count {
            if repeated.contains(index) {
                index = repeated.upperBound
                continue
            }
            let text = lines[index]
            index += 1
            if timings, BuildLineGrammar.holdsTimingMark(text) {
                if let entry = BuildLineGrammar.timingEntry(text) {
                    file.entries.append(entry)
                    continue
                }
                file.unparsed += 1
            }
            if BuildLineGrammar.isStructural(text) {
                continue
            }
            if let header = BuildLineGrammar.header(text[...]) {
                let read = diagnostic(header, following: lines[index...])
                file.diagnostics.append(read.diagnostic)
                repeated = read.lines.repeated
                index += read.lines.taken
                continue
            }
            if BuildLineGrammar.starts(text, with: warningPrefix) {
                file.otherWarnings += 1
            }
        }
        return file
    }

    /// The `following` lines that the message `header` begins takes, by the
    /// picture after it; nil when no picture shows it. The picture starts
    /// right after the message, and has a row that ends with the message's
    /// first line, which the others follow as they follow it here.
    private static func echo(of header: DiagnosticHeader, in following: ArraySlice<String>) -> MessageLines? {
        let echoes = header.echoes
        let near = following.prefix(echoLimit)
        for row in near.indices where DiagnosticHeader.isEcho(near[row], of: echoes) {
            let taken = zip(following, following[(row + 1)...]).prefix { $0 == $1 }.count
            let picture = following.startIndex + taken
            if picture < row, BuildLineGrammar.startsPicture(following[picture]) {
                return MessageLines(taken: taken, repeated: (row + 1)..<(row + 1 + taken))
            }
        }
        return nil
    }

    /// How many of the `following` lines a message that no picture repeats,
    /// whose first line is `first`, takes: up to the last, of those that can
    /// continue it, after which the joined text ends with an ID or a group,
    /// since a quoted source line ending ` [word]` reads as one, but the real
    /// suffix comes on a later line; when none does, up to a later line that
    /// ends it so before a picture (`lateEnd`), or all of them when there is
    /// none.
    private static func continuation(of first: Substring, in following: ArraySlice<String>) -> Int {
        var joined = String(first)
        var taken = 0
        var complete = DiagnosticText(joined).isComplete ? 0 : nil
        for line in following.prefix(continuationLimit) {
            guard BuildLineGrammar.continues(line) else {
                break
            }
            joined += "\n" + line
            taken += 1
            if DiagnosticText(joined).isComplete {
                complete = taken
            }
        }
        return complete ?? lateEnd(in: following, after: taken) ?? taken
    }

    /// How many of the `following` lines a message takes that has no ID or
    /// group in the first `taken`: the blank ones and those `continuesLate`
    /// lets in, up to the first other, when that one starts the picture (a
    /// numbered row of source or an origin note) and the line directly before
    /// it ends with an ID or a group; nil otherwise. No
    /// other end counts: a quoted source line ending ` [word]` can come before
    /// a blank line, and so can another tool's, after a message with no ID.
    private static func lateEnd(in following: ArraySlice<String>, after taken: Int) -> Int? {
        let near = following.prefix(lateEndLimit + 1).dropFirst(taken)
        let open = near.prefix { BuildLineGrammar.isBlank($0) || BuildLineGrammar.continuesLate($0) }
        guard let last = open.last, DiagnosticText(last).isComplete,
              let picture = near.dropFirst(open.count).first, BuildLineGrammar.startsPicture(picture)
        else {
            return nil
        }
        return taken + open.count
    }

    /// The diagnostic `header` begins, and the `following` lines its
    /// message's continuation took (the origin note after a diagnostic in a
    /// macro expansion, and the picture after that, are read, not taken).
    private static func diagnostic(
        _ header: DiagnosticHeader,
        following: ArraySlice<String>
    ) -> (diagnostic: BuildDiagnostic, lines: MessageLines) {
        let lines = echo(of: header, in: following)
            ?? MessageLines(taken: continuation(of: header.message, in: following))
        let joined = ([String(header.message)] + following.prefix(lines.taken)).joined(separator: "\n")
        let rest = following.dropFirst(lines.taken)
        var origin = rest.first.flatMap(BuildLineGrammar.originPlace)
        if case .unknown = header.location {
            origin = nil
        }
        let text = DiagnosticText(joined)
        var diagnostic = BuildDiagnostic(
            severity: header.severity,
            location: header.location,
            message: text.message,
            identifier: text.identifier,
            group: text.group,
            origin: origin
        )
        if case .file = header.location, origin != nil {
            diagnostic.excerpt = ExpansionExcerpt(rows: rest.dropFirst(), header: header, continuation: lines.taken)
        }
        return (diagnostic, lines)
    }
}

//
//  BuildOutputInterpreter.swift
//  SwiftStatsCoreTests
//
//  Turns one generated build-output file's decisions into its lines,
//  written and labelled, in three steps. Guard: a wild line, whose reading
//  isn't stated, gets an `info: ` line on each side, which ends any
//  message, so it can't join one or take the lines after it, and every
//  stated line reads as if it weren't there; a malformed timing line just after a header or plain
//  line, which the reader took into a message until B10's fix (step 7a),
//  gets a blank line before it under the current rules and is marked as
//  B10's shape under the decided ones. Then the first `lineCap` lines
//  are kept (design D7). Write: each line takes its decoration's line
//  break, and each but a wild line its escape, an escape that would join
//  the Character after it moving to the line's end; an empty last line
//  always ends with a line break (unterminated, it isn't a line). Label:
//  by the rules `BuildOutputReader`'s doc comment states, over the lines'
//  kinds, which the generator knows by construction: a timing line is an
//  entry and a malformed or overlong one is counted (standard error only);
//  structure is skipped; a header takes the plain lines after it, at most
//  `continuationLimit`, up to the last after which its text ends with an ID
//  or a group (when none does, those `lateEnd` counts, past the limit or
//  blank lines, to a line that ends so before a picture, or all of them),
//  and reads its ID and group from that line; the origin of any header but
//  one at `<unknown>` is the note right after what it took; a `warning: `
//  line is counted; anything else is ignored. Nothing here calls the reader.
//

import Foundation
@testable import SwiftStatsCore

/// Writes and labels generated build-output files.
enum BuildOutputInterpreter {
    /// A header's message as read.
    struct Message {
        /// The diagnostic the header begins.
        let diagnostic: BuildDiagnostic
        /// How many lines after the header its message took.
        let consumed: Int
        /// What the header has, from how its message read.
        let traits: Set<BuildLineTrait>
    }

    /// The most lines a file has (assumed, design D7: room for a message
    /// that crosses the continuation limit, with lines around it).
    static let lineCap = 40
    /// The most lines a message takes after its header, as
    /// `BuildOutputReader`'s doc comment states ("at most 20"); stated
    /// here, not read from the reader, so a change there shows.
    static let continuationLimit = 20
    /// What a line that isn't indented names a severity with, which ends a
    /// message read past a blank line or the limit.
    private static let severityMarks = BuildDiagnostic.Severity.allCases.map { Array(": \($0.rawValue): ".utf8) }

    /// The lines `file` holds, written and labelled under `rules`; its
    /// timing lines are read only when `timings` (standard error).
    static func lines(of file: BuildFileDraft, rules: BuildOutputGen.Rules, timings: Bool) -> [GeneratedBuildLine] {
        let drafts = Array(guarded(file.blocks.flatMap(\.self), rules: rules).prefix(lineCap))
        let labels = label(drafts, timings: timings)
        return drafts.indices.map { index in
            let decoration = file.decorations.indices.contains(index) ? file.decorations[index] : .plain
            let unterminated = index == drafts.count - 1 && file.terminated == false
            return written(drafts[index], label: labels[index], decoration: decoration, unterminated: unterminated)
        }
    }

    /// The labels of `drafts`: what each reads as, and what a header has
    /// from how its message read.
    static func label(
        _ drafts: [BuildLineDraft],
        timings: Bool
    ) -> [(reading: BuildLineReading, traits: Set<BuildLineTrait>)] {
        var labels = drafts.map { (reading: reading(of: $0.shape, timings: timings), traits: Set<BuildLineTrait>()) }
        var index = 0
        while index < drafts.count {
            guard let message = message(at: index, in: drafts) else {
                index += 1
                continue
            }
            labels[index] = (.diagnostic(message.diagnostic), message.traits)
            for taken in (index + 1)..<(index + 1 + message.consumed) {
                labels[taken].reading = .continuation
            }
            index += 1 + message.consumed
        }
        return labels
    }

    /// The message of the header at `index`, read from the plain lines
    /// after it; nil when the line there isn't a header.
    static func message(at index: Int, in drafts: [BuildLineDraft]) -> Message? {
        guard case let .header(location, severity, first) = drafts[index].shape else {
            return nil
        }
        let run = drafts[(index + 1)...].prefix(while: \.shape.continuesMessage).compactMap { draft -> SuffixedText? in
            if case .plain(let text) = draft.shape {
                return text
            }
            return nil
        }
        let candidates = [first] + run.prefix(continuationLimit)
        let consumed = candidates.lastIndex(where: \.isComplete)
            ?? lateEnd(of: drafts[(index + 1)...])
            ?? candidates.count - 1
        let taken = [first] + drafts[(index + 1)...].prefix(consumed).map(text)
        let last = taken[consumed]
        var origin: BuildPlace?
        if drafts.indices.contains(index + 1 + consumed),
           case .origin(let place) = drafts[index + 1 + consumed].shape {
            origin = place
        }
        if case .unknown = location {
            origin = nil
        }
        let diagnostic = BuildDiagnostic(
            severity: severity,
            location: location,
            message: (taken.dropLast().map(\.rendered) + [last.readMessage]).joined(separator: "\n"),
            identifier: last.readIdentifier,
            group: last.readGroup,
            origin: origin
        )
        let traits = traits(of: diagnostic, taken: taken, candidates: candidates.count, run: run.count)
        return Message(diagnostic: diagnostic, consumed: consumed, traits: traits)
    }

    /// How many of the lines `after` a header its message takes when none
    /// it can take at once ends with an ID or a group: all the blank ones and
    /// the plain ones that name no severity, or are indented, before the first
    /// line of another kind, when that line is a picture's (a row of source or
    /// an origin note) and the one directly before it is plain and ends so; nil
    /// otherwise. `BuildOutputReader`'s limit of 200 lines is past `lineCap`.
    private static func lateEnd(of after: ArraySlice<BuildLineDraft>) -> Int? {
        let end = after.firstIndex { draft in
            guard draft.shape.continuesMessage else {
                return draft.shape != .blank
            }
            return draft.text.unicodeScalars.first?.properties.isWhitespace != true
                && severityMarks.contains(where: draft.bytes.contains)
        }
        guard let end, end > after.startIndex, isPicture(after[end].shape),
              case .plain(let last) = after[end - 1].shape, last.isComplete
        else {
            return nil
        }
        return end - after.startIndex
    }

    /// Whether a line of `shape` is what the compiler prints first after a
    /// diagnostic: a numbered row of source or an origin note.
    private static func isPicture(_ shape: BuildLineShape) -> Bool {
        switch shape {
        case .origin, .sourceRow:
            true

        default:
            false
        }
    }

    /// The text of `draft` as a message's line: a plain line's as its block
    /// wrote it, and a blank line's white space.
    private static func text(_ draft: BuildLineDraft) -> SuffixedText {
        if case .plain(let text) = draft.shape {
            return text
        }
        return SuffixedText(draft.text)
    }

    /// What a line of `shape` reads as outside a message; a header's label
    /// is set from its message instead.
    private static func reading(of shape: BuildLineShape, timings: Bool) -> BuildLineReading {
        switch shape {
        case .blank, .origin, .sourceRow, .structural:
            .skipped

        case .header, .plain, .stopper:
            .ignored

        case .malformedTiming, .overlongTiming:
            timings ? .unparsedTiming : .unstated

        case .otherWarning:
            .otherWarning

        case .timing(let entry):
            timings ? .entry(entry) : .unstated

        case .wild:
            .unstated
        }
    }

    /// What a header has, from its `diagnostic` and the `taken` lines of
    /// the `candidates` it could take, out of a `run` of plain lines.
    private static func traits(
        of diagnostic: BuildDiagnostic,
        taken: [SuffixedText],
        candidates: Int,
        run: Int
    ) -> Set<BuildLineTrait> {
        var traits: Set<BuildLineTrait> = []
        if run > continuationLimit {
            traits.insert(.crossesLimit)
        }
        if taken.count < candidates {
            traits.insert(.surplus)
        }
        if taken.dropLast().contains(where: \.isComplete) {
            traits.insert(.innerSuffix)
        }
        if diagnostic.identifier == nil, diagnostic.group == nil {
            traits.insert(.noSuffix)
        }
        if case .macro = diagnostic.location, diagnostic.origin != nil {
            traits.insert(.macroOrigin)
        }
        if case .unknown = diagnostic.location {
            traits.insert(.unknownPlace)
        }
        return traits
    }

    /// `drafts` with a line that ends a message around each wild line, and a
    /// blank one before each malformed timing line a message might take
    /// (current rules) or that line marked as B10's shape (decided rules).
    private static func guarded(_ drafts: [BuildLineDraft], rules: BuildOutputGen.Rules) -> [BuildLineDraft] {
        var guarded: [BuildLineDraft] = []
        for draft in drafts {
            switch draft.shape {
            case .wild:
                guarded += [.insertedStop, draft, .insertedStop]

            case .malformedTiming where mayContinue(guarded.last):
                guarded += rules == .current ? [.insertedBlank, draft] : [draft.adding(.shapeB10)]

            default:
                guarded.append(draft)
            }
        }
        return guarded
    }

    /// Whether a message may be open after `line`: it is a header or a
    /// plain line.
    private static func mayContinue(_ line: BuildLineDraft?) -> Bool {
        guard let line else {
            return false
        }
        if case .header = line.shape {
            return true
        }
        return line.shape.continuesMessage
    }

    /// `draft` written with `decoration`, labelled with `label`, with no
    /// line break when `unterminated` and not empty. A draft's own escape
    /// (the B24 block's, which only the decided rules generate) replaces the
    /// decoration's and stays where it joins the Character after it; a
    /// decoration's escape moves to the line's end instead. A wild line
    /// takes no escape, only its line break.
    private static func written(
        _ draft: BuildLineDraft,
        label: (reading: BuildLineReading, traits: Set<BuildLineTrait>),
        decoration: BuildLineDecoration,
        unterminated: Bool
    ) -> GeneratedBuildLine {
        var traits = draft.traits.union(label.traits)
        var bytes = draft.bytes
        if draft.shape != .wild {
            let escape = draft.escape ?? decoration.escape
            let written = BuildLineDecoration.written(draft.text, escape: escape, keepJoins: draft.escape != nil)
            bytes = written.bytes
            if escape != nil {
                traits.insert(.escaped)
            }
            if case .truncated = escape {
                traits.insert(.truncatedEscape)
            }
            if written.joinsKept {
                traits.insert(.shapeB24)
            }
        }
        var lineBreak = "\n"
        if unterminated, bytes.isEmpty == false {
            lineBreak = ""
            traits.insert(.unterminated)
        } else if decoration.carriageReturn, bytes.last != UInt8(ascii: "\r") {
            lineBreak = "\r\n"
            traits.insert(.carriageReturnLineFeed)
        }
        return GeneratedBuildLine(
            shape: draft.shape,
            text: draft.text,
            written: bytes,
            lineBreak: lineBreak,
            reading: label.reading,
            traits: traits
        )
    }
}

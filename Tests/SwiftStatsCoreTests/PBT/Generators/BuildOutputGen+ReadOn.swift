//
//  BuildOutputGen+ReadOn.swift
//  SwiftStatsCoreTests
//
//  Messages read on, past a blank line or the limit, to the line that ends
//  with an ID directly before a picture, and those that aren't, since no such
//  line comes: what a block puts after a blank line, and what generated lines
//  have of each.
//

import PropertyBased
@testable import SwiftStatsCore

extension BuildOutputGen {
    /// What follows the plain line after a blank one: nothing, so what was
    /// after the blank line is no part of the message; a line from `picture`,
    /// so it is when the plain line ends with an ID; or a blank line, a plain
    /// one that ends with an ID and a line from `picture`, so the message
    /// goes on to there, past any suffix before the blank line.
    static func lateTail(
        _ picture: Generator<BuildLineDraft, some Sequence>
    ) -> Generator<[BuildLineDraft], AnySequence<Any>> {
        Gen.frequency(
            (classWeight, Gen.always([])),
            (classWeight, picture.map { [$0] }),
            (classWeight, zip(blank, identifiedContinuation, picture).map { [$0, $1, $2] })
        )
        .eraseToAny()
    }

    /// Whether, in `lines`, a message took a blank line: a later line ends
    /// it with an ID or a group.
    static func readsPastBlank(_ lines: [GeneratedBuildLine]) -> Bool {
        lines.contains { $0.shape == .blank && $0.reading == .continuation }
    }

    /// Whether, in `lines`, a message took more lines than the limit: a
    /// later line ends it with an ID or a group.
    static func readsPastLimit(_ lines: [GeneratedBuildLine]) -> Bool {
        lines.split { $0.reading != .continuation }.contains { $0.count > BuildOutputInterpreter.continuationLimit }
    }

    /// Whether, in `lines`, a message took a blank line right after one that
    /// ends with an ID or a group: a quoted line ending ` [word]` isn't its
    /// end.
    static func readsPastSuffix(_ lines: [GeneratedBuildLine]) -> Bool {
        zip(lines, lines.dropFirst()).contains { line, next in
            line.reading == .continuation && isComplete(line)
                && next.shape == .blank && next.reading == .continuation
        }
    }

    /// Whether, in `lines`, a message with no ID or group ends at a blank
    /// line though a plain line after it, with only plain and blank ones
    /// between, ends with one: no picture comes directly after that.
    static func leavesSuffix(_ lines: [GeneratedBuildLine]) -> Bool {
        lines.indices.contains { index in
            guard lines[index].traits.contains(.noSuffix) else {
                return false
            }
            let after = lines[(index + 1)...].drop { $0.reading == .continuation }
            return after.first?.shape == .blank
                && after.prefix { $0.shape == .blank || $0.shape.continuesMessage }.contains(where: isComplete)
        }
    }

    /// Whether `lines` end with a message read on past a blank line or the
    /// limit: the line after them, its picture's, is why it was.
    static func endsReadOn(_ lines: ArraySlice<GeneratedBuildLine>) -> Bool {
        let taken = lines.reversed().prefix { $0.reading == .continuation }
        return taken.contains { $0.shape == .blank } || taken.count > BuildOutputInterpreter.continuationLimit
    }

    /// Whether `line` is a plain one that ends with an ID or a group.
    private static func isComplete(_ line: GeneratedBuildLine) -> Bool {
        if case .plain(let text) = line.shape {
            return text.isComplete
        }
        return false
    }
}

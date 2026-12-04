//
//  CheckerBuildGen.swift
//  SwiftStatsCoreTests
//
//  Build output inside the line accounting of `Scripts/index-check.py
//  build-lines`, for the differential exporter (design §6): the output
//  `BuildOutputGen` draws under the decided rules, built from its pieces
//  (texts, numbers, path segments, messages, continuations, footnotes,
//  recorded groups, the interpreter that writes the lines), less every
//  line the checker classes unaccounted, so a drawn case is one it can
//  compare. Left out by construction, each for the checker rule it meets:
//  a relative path (its places are absolute or `@`: the roots here are
//  `BuildOutputGen.roots` less `Sources`, decoys and origin notes
//  included); a function body's timing line whose declaration doesn't
//  end with `@` and the line's own place (it requires one, a by-design
//  difference: declarations here end so); any other line holding
//  `ms<TAB>` that is no entry (a malformed, overlong or empty-declaration
//  line, a Prepend scalar before `ms`), so B10's interruption is by a
//  valid timing line only; a header wrong in one field; a `note: ` or
//  `remark: ` line with no place, or a decorated line that is none of
//  the checker's notes; a `warning: ` line of no known form, or Swift
//  Build's summary form with a space in its place (the checker ends that
//  place at the first space); an escape the checker doesn't strip (a
//  sequence cut off, and `ESC 7`, whose second character is below 0x40:
//  it takes only `ESC` and 0x40 to 0x5F); and wild lines (any scalars, or
//  bytes that aren't UTF-8); and a timing line in the task log, which
//  the checker fails (the reader takes timings from the standard error
//  only): a diagnostic echoed into the log leaves out the timing line
//  that interrupted it in the standard error, as a real log's copy would.
//  The blocks and weights are `BuildOutputGen`'s; the file sizes,
//  decorations' rates and the echo of a diagnostic into the log are too.
//  The blocks are in `CheckerBuildGen+Blocks.swift`.
//

import PropertyBased
@testable import SwiftStatsCore

/// Build output the line accounting checker accounts for.
enum CheckerBuildGen {
    /// Where paths start: `BuildOutputGen.roots` less the relative one.
    static let roots = BuildOutputGen.roots.filter { $0.hasPrefix("/") || $0.hasPrefix("@") }
    /// The roots with no space, for Swift Build's summary form.
    static let spacelessRoots = roots.filter { $0.contains(" ") == false }

    /// What may end a path: nothing, or a Prepend scalar just before its
    /// line's `:` (B23's shape, which both readers take on code points).
    static let pathEnd = Gen.frequency(
        (BuildOutputGen.plainEndWeight, Gen.always("")),
        (BuildOutputGen.fixedShapeWeight, Pick.element(of: UnicodeGen.prepend))
    )

    /// An absolute or `@` path: a root, up to two segments of any kind and
    /// a `.swift` file name.
    static let path = zip(
        Pick.element(of: roots),
        BuildOutputGen.segment.array(of: BuildOutputGen.pathSegments),
        BuildOutputGen.word,
        pathEnd
    )
    .map(joinedPath)

    /// An absolute or `@` path with no space: segments of words only.
    static let spacelessPath = zip(
        Pick.element(of: spacelessRoots),
        BuildOutputGen.word.array(of: BuildOutputGen.pathSegments),
        BuildOutputGen.word,
        pathEnd
    )
    .map(joinedPath)

    /// A file's place at `path`.
    static let filePlace = zip(path, BuildOutputGen.number, BuildOutputGen.number).map(place)

    /// A file's place with no space.
    static let spacelessPlace = zip(spacelessPath, BuildOutputGen.number, BuildOutputGen.number).map(place)

    /// A timing line's place: a file's, or nil for `<invalid loc>`.
    static let timingPlace = Gen.frequency(
        (BuildOutputGen.classWeight, Gen.always(BuildOutputGen.FilePlace?.none)),
        (BuildOutputGen.fileWeight, filePlace.map { BuildOutputGen.FilePlace?.some($0) })
    )

    /// A header's place: a file's, a macro expansion's or `<unknown>:<line>`.
    static let headerPlace = Gen.frequency(
        (BuildOutputGen.fileWeight, filePlace.map { place in
            BuildOutputGen.HeaderPlace(text: place.text, location: .file(place.place), traits: place.traits)
        }),
        (BuildOutputGen.classWeight, zip(
            Pick.element(of: BuildOutputGen.macroNames),
            BuildOutputGen.number,
            BuildOutputGen.number
        )
        .map(BuildOutputGen.macroPlace)),
        (BuildOutputGen.classWeight, BuildOutputGen.number.map { line in
            BuildOutputGen.HeaderPlace(text: "<unknown>:\(line.text)", location: .unknown(line: line.value), traits: [])
        })
    )

    /// The escapes the checker strips: a CSI colour, a CSI with an
    /// intermediate byte, and OSC-8 links ended by BEL or `ESC \`.
    static let escape = Gen.frequency(
        (BuildOutputGen.classWeight, zip(BuildOutputGen.position, BuildOutputGen.position).map { start, end in
            BuildLineDecoration.Escape.csi(start: start, end: end)
        }),
        (BuildOutputGen.classWeight, zip(BuildOutputGen.position, BuildOutputGen.position).map { start, end in
            BuildLineDecoration.Escape.oscBell(start: start, end: end)
        }),
        (BuildOutputGen.classWeight, zip(BuildOutputGen.position, BuildOutputGen.position).map { start, end in
            BuildLineDecoration.Escape.oscTerminated(start: start, end: end)
        }),
        (BuildOutputGen.classWeight, BuildOutputGen.position.map { BuildLineDecoration.Escape.cursorStyle($0) })
    )

    /// One line's decoration: CRLF or LF, and maybe an escape.
    static let decoration = zip(
        Gen.bool(BuildOutputGen.carriageReturnRate),
        escape.optional(valueRate: BuildOutputGen.escapeRate)
    )
    .map { BuildLineDecoration(carriageReturn: $0, escape: $1) }

    /// A generated build's standard error and task log, the log maybe
    /// opening with one of the standard error's diagnostics, less any
    /// timing line that interrupted it.
    static let output = zip(
        file(errorBlock, blocks: BuildOutputGen.errorBlocks),
        file(logBlock, blocks: BuildOutputGen.logBlocks),
        Gen<Int>.value(in: 0...BuildOutputGen.echoBound).optional(valueRate: BuildOutputGen.echoRate)
    )
    .map { stderr, log, echo in
        GeneratedBuildOutput(
            rules: .decided,
            stderr: stderr,
            log: BuildOutputGen.echoed(log, from: withoutTimings(stderr), at: echo)
        )
    }
    .eraseToAny()

    /// A block of the standard error, timing lines included.
    static let errorBlock = Gen.frequency(
        (BuildOutputGen.timingWeight, timing.map { [$0] }),
        (BuildOutputGen.repeatedBodyWeight, repeatedTiming),
        (BuildOutputGen.diagnosticWeight, diagnostic),
        (BuildOutputGen.macroOriginWeight, macroOrigin),
        (BuildOutputGen.blankEndedWeight, blankEnded),
        (BuildOutputGen.nearFootnoteWeight, nearFootnoted),
        (BuildOutputGen.stopEndedWeight, stopEnded),
        (BuildOutputGen.interruptedWeight, interruptedDiagnostic),
        (BuildOutputGen.classWeight, BuildOutputGen.recorded(timings: true)),
        (BuildOutputGen.sharedWeight, line.map { [$0] })
    )
    .eraseToAny()

    /// A block of the task log: no timing lines, which it never holds.
    static let logBlock = Gen.frequency(
        (BuildOutputGen.diagnosticWeight, diagnostic),
        (BuildOutputGen.macroOriginWeight, macroOrigin),
        (BuildOutputGen.blankEndedWeight, blankEnded),
        (BuildOutputGen.nearFootnoteWeight, nearFootnoted),
        (BuildOutputGen.stopEndedWeight, stopEnded),
        (BuildOutputGen.classWeight, BuildOutputGen.recorded(timings: false)),
        (BuildOutputGen.sharedWeight, line.map { [$0] })
    )
    .eraseToAny()

    /// `file` with no timing line, for echoing into the task log: removing
    /// lines inside blocks keeps each diagnostic block's header first, so
    /// the echo picks the same block it would have.
    static func withoutTimings(_ file: BuildFileDraft) -> BuildFileDraft {
        let blocks = file.blocks.map { block in
            block.filter { line in
                if case .timing = line.shape {
                    return false
                }
                return true
            }
        }
        return BuildFileDraft(blocks: blocks, decorations: file.decorations, terminated: file.terminated)
    }

    /// A file of `blocks` blocks drawn from `block`, with its decorations
    /// and final line break.
    static func file(
        _ block: Generator<[BuildLineDraft], AnySequence<Any>>,
        blocks: ClosedRange<Int>
    ) -> Generator<BuildFileDraft, AnySequence<Any>> {
        zip(
            block.array(of: blocks),
            decoration.array(of: BuildOutputGen.decorationCount),
            Gen.bool(BuildOutputGen.terminatedRate)
        )
        .map { BuildFileDraft(blocks: $0, decorations: $1, terminated: $2) }
        .eraseToAny()
    }

    /// The path of `root`, `segments` and the file `name`, then `end`.
    static func joinedPath(
        root: String,
        segments: [String],
        name: String,
        end: String
    ) -> (text: String, prepended: Bool) {
        (([root] + segments + [name + ".swift"]).joined(separator: "/") + end, end.isEmpty == false)
    }

    /// The place at `path`, `line` and `column`.
    static func place(
        path: (text: String, prepended: Bool),
        line: (text: String, value: Int),
        column: (text: String, value: Int)
    ) -> BuildOutputGen.FilePlace {
        BuildOutputGen.FilePlace(
            text: "\(path.text):\(line.text):\(column.text)",
            place: BuildPlace(path: path.text, line: line.value, column: column.value),
            traits: path.prepended ? [.shapeB23] : []
        )
    }
}

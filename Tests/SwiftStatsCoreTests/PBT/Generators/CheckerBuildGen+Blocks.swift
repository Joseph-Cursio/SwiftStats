//
//  CheckerBuildGen+Blocks.swift
//  SwiftStatsCoreTests
//
//  The blocks of `CheckerBuildGen`: `BuildOutputGen`'s, each at the
//  checker's places. Timing lines within B1's bound, at a place or
//  `<invalid loc>`, a function body's declaration ending with `@` and the
//  line's own place field; a function body timed more than once at one
//  place; diagnostics in every place form with their continuations (short,
//  long, or long with the ID past the limit), decoys, origin notes and
//  their near misses, and excerpts; a macro diagnostic before an origin
//  note; messages with no ID ended by a blank line that isn't spaces only
//  (or read on past it to an ID directly before a picture), an empty line or
//  a footnote, or taking a line that is a footnote but for one part; a
//  diagnostic interrupted by a valid timing line (B10); recorded groups; and
//  single lines: plain text, excerpts and boxes, `info: ` and `error: `
//  lines and footnotes, SwiftPM's package warning and Swift Build's summary
//  form, blank lines, and a plain line with an escape just before a
//  Character that joins its last scalar (B24).
//

import PropertyBased
@testable import SwiftStatsCore

extension CheckerBuildGen {
    /// The escapes of a joined escape the checker strips, placed before the
    /// Character at a position: a CSI and an OSC-8 link ended by `ESC \`
    /// (`BuildOutputGen.joinedEscapes` less its two-character escape).
    static let joinedEscapes: [@Sendable (Int) -> BuildLineDecoration.Escape] = [
        { .csi(start: $0, end: $0) },
        { .oscTerminated(start: $0, end: $0) }
    ]
    /// How `info: ` and `error: ` lines start.
    static let stopperStarts = ["info: ", "error: "]

    /// A function body's declaration but for its place:
    /// `<kind> <Module>.(file).<name>()`.
    static let declarationHead = zip(
        Pick.element(of: BuildOutputGen.declarationKinds),
        BuildOutputGen.word,
        BuildOutputGen.word
    )
    .map { kind, module, name in "\(kind) \(module).(file).\(name)()" }

    /// A valid timing line: an expression's, or a function body's whose
    /// declaration ends with `@` and the place field.
    static let timing = zip(
        BuildOutputGen.time,
        timingPlace,
        declarationHead.optional(valueRate: BuildOutputGen.declarationRate)
    )
    .map { time, place, head in
        let field = place?.text ?? BuildOutputGen.invalidLocation
        let declaration = head.map { $0 + "@" + field }
        let entry = TimingEntry(
            kind: declaration == nil ? .expression : .function,
            hundredths: time.hundredths,
            place: place?.place,
            declaration: declaration
        )
        let fields = [time.text + "ms", field] + [declaration].compactMap(\.self)
        return BuildLineDraft(.timing(entry), text: fields.joined(separator: "\t"), traits: place?.traits ?? [])
    }

    /// A function body timed more than once: timing lines at one place with
    /// one declaration, each with its own time.
    static let repeatedTiming = zip(
        BuildOutputGen.time.array(of: BuildOutputGen.repeatedTimings),
        filePlace,
        declarationHead
    )
    .map { times, place, head in
        let declaration = head + "@" + place.text
        return times.map { time in
            let entry = TimingEntry(
                kind: .function,
                hundredths: time.hundredths,
                place: place.place,
                declaration: declaration
            )
            let text = time.text + "ms\t" + place.text + "\t" + declaration
            return BuildLineDraft(.timing(entry), text: text, traits: place.traits)
        }
    }

    /// A diagnostic's first line, its message sometimes empty, sometimes
    /// after a decoy place.
    static let header = zip(
        headerPlace,
        Pick.element(of: BuildOutputGen.severities),
        BuildOutputGen.headerMessage,
        zip(filePlace, Pick.element(of: BuildOutputGen.severities)).optional(valueRate: BuildOutputGen.decoyRate),
        Gen.bool(BuildOutputGen.emptyMessageRate)
    )
    .map { place, severity, message, decoy, empty in
        guard empty else {
            return BuildOutputGen.headerLine(place: place, severity: severity, message: message, decoy: decoy)
        }
        return BuildLineDraft(
            .header(location: place.location, severity: severity, message: SuffixedText("")),
            text: "\(place.text): \(severity.rawValue):",
            traits: place.traits.union([.emptyMessage])
        )
    }

    /// A macro expansion's origin note, exact or padded, or a near miss: a
    /// decorated note at a file's place that names no origin.
    static let origin = Gen.frequency(
        (BuildOutputGen.exactOriginWeight, zip(Pick.element(of: BuildOutputGen.originDecorations), filePlace)
            .map { decoration, place in
                let text = "\(decoration)\(place.text): note: \(BuildOutputGen.originNote)"
                return BuildLineDraft(.origin(place.place), text: text, traits: place.traits)
            }),
        (BuildOutputGen.classWeight, zip(
            Pick.element(of: BuildOutputGen.originDecorations),
            filePlace,
            Pick.element(of: BuildOutputGen.originTrailings)
        )
        .map { decoration, place, padding in
            let text = "\(decoration)\(place.text): note: \(BuildOutputGen.originNote)\(padding)"
            return BuildLineDraft(.origin(place.place), text: text, traits: place.traits.union([.paddedOrigin]))
        }),
        (BuildOutputGen.classWeight, zip(
            Pick.element(of: BuildOutputGen.originDecorations),
            filePlace,
            Pick.element(of: BuildOutputGen.otherSeverities)
        )
        .map { decoration, place, severity in
            let text = "\(decoration)\(place.text): \(severity.rawValue): \(BuildOutputGen.originNote)"
            return BuildLineDraft(.structural, text: text, traits: place.traits.union([.nearOrigin]))
        }),
        (BuildOutputGen.classWeight, zip(Pick.element(of: BuildOutputGen.originDecorations), filePlace)
            .map { decoration, place in
                let ending = BuildOutputGen.untrimmedEnding
                let text = "\(decoration)\(place.text): note: \(BuildOutputGen.originNote)\(ending)"
                return BuildLineDraft(.structural, text: text, traits: place.traits.union([.nearOrigin]))
            })
    )

    /// An excerpt line, an excerpt's echo of a diagnostic, a box, or an
    /// excerpt line in a macro expansion's box: `BuildOutputGen.structural`
    /// less its decorated lines with no place.
    static let structural = Gen.frequency(
        (BuildOutputGen.fileWeight, zip(
            Gen<Int>.value(in: 1...BuildOutputGen.largestExcerptLine),
            BuildOutputGen.text,
            BuildOutputGen.word.optional(valueRate: BuildOutputGen.excerptSuffixRate)
        )
        .map { line, text, suffix in (.sourceRow, "\(line) | \(text)" + (suffix.map { " [\($0)]" } ?? "")) }),
        (BuildOutputGen.classWeight, zip(BuildOutputGen.text, Pick.element(of: BuildOutputGen.identifiers))
            .map { (.structural, "   |     `- warning: \($0) [\($1)]") }),
        (BuildOutputGen.classWeight, Pick.element(of: BuildOutputGen.structureLines).map { (.structural, $0) }),
        (BuildOutputGen.classWeight, BuildOutputGen.text.map { (.structural, "   |1 | " + $0) })
    )
    .map { (shape: BuildLineShape, text: String) in BuildLineDraft(shape, text: text, traits: []) }

    /// A diagnostic: its first line, continuations, maybe an origin note,
    /// and excerpts.
    static let diagnostic = zip(
        header,
        BuildOutputGen.continuations,
        origin.optional(valueRate: BuildOutputGen.originRate),
        structural.array(of: BuildOutputGen.excerptCount)
    )
    .map { header, continuations, origin, excerpts in
        [header] + continuations + [origin].compactMap(\.self) + excerpts
    }
    .eraseToAny()

    /// A macro diagnostic right before an origin note or a near miss.
    static let macroOrigin = zip(
        Pick.element(of: BuildOutputGen.macroNames),
        BuildOutputGen.number,
        BuildOutputGen.number,
        Pick.element(of: BuildOutputGen.severities),
        BuildOutputGen.headerMessage,
        origin
    )
    .map { name, line, column, severity, message, origin in
        let place = BuildOutputGen.macroPlace(name: name, line: line, column: column)
        return [BuildOutputGen.headerLine(place: place, severity: severity, message: message, decoy: nil), origin]
    }
    .eraseToAny()

    /// A message with no ID, a blank line that isn't spaces only, a plain
    /// line, which ends with an ID in half, and what says whether the message
    /// takes them.
    static let blankEnded = zip(
        headerPlace,
        Pick.element(of: BuildOutputGen.severities),
        BuildOutputGen.text,
        Pick.element(of: BuildOutputGen.otherBlanks),
        BuildOutputGen.afterBlank,
        BuildOutputGen.lateTail(structural)
    )
    .map { place, severity, body, blank, after, tail in
        [
            BuildOutputGen.headerLine(place: place, severity: severity, message: SuffixedText(body), decoy: nil),
            BuildLineDraft(.blank, text: blank, traits: []),
            after
        ] + tail
    }
    .eraseToAny()

    /// A message with no ID taking a line that is a footnote but for one
    /// part.
    static let nearFootnoted = zip(
        headerPlace,
        Pick.element(of: BuildOutputGen.severities),
        BuildOutputGen.text,
        Pick.element(of: BuildOutputGen.NearFootnote.allCases),
        BuildOutputGen.word,
        BuildOutputGen.word
    )
    .map { place, severity, body, form, first, second in
        let taken = SuffixedText(form.text(first, second))
        return [
            BuildOutputGen.headerLine(place: place, severity: severity, message: SuffixedText(body), decoy: nil),
            BuildLineDraft(.plain(taken), text: taken.rendered, traits: [])
        ]
    }
    .eraseToAny()

    /// A message with no ID, an empty line or a footnote, and a plain line
    /// the line before keeps out of the message.
    static let stopEnded = zip(
        headerPlace,
        Pick.element(of: BuildOutputGen.severities),
        BuildOutputGen.text,
        Gen.frequency(
            (BuildOutputGen.classWeight, Gen.always(BuildLineDraft(.blank, text: "", traits: []))),
            (BuildOutputGen.classWeight, BuildOutputGen.footnote.map { BuildLineDraft(.stopper, text: $0, traits: []) })
        ),
        BuildOutputGen.continuation
    )
    .map { place, severity, body, stop, after in
        let first = BuildOutputGen.headerLine(place: place, severity: severity, message: SuffixedText(body), decoy: nil)
        return [first, stop, after]
    }
    .eraseToAny()

    /// A diagnostic interrupted by a valid timing line (B10): a header with
    /// no ID, up to two plain lines, the timing line, and maybe a plain
    /// line ending in an ID, which the message would have taken had the
    /// timing line continued it.
    static let interruptedDiagnostic = zip(
        zip(headerPlace, Pick.element(of: BuildOutputGen.severities), BuildOutputGen.text),
        BuildOutputGen.unsuffixedContinuation.array(of: BuildOutputGen.interruptedRun),
        timing,
        BuildOutputGen.identifiedContinuation.optional(valueRate: BuildOutputGen.resumedRate)
    )
    .map { header, run, interruption, resumed in
        let (place, severity, body) = header
        let first = BuildOutputGen.headerLine(place: place, severity: severity, message: SuffixedText(body), decoy: nil)
        return [first] + run + [interruption] + [resumed].compactMap(\.self)
    }
    .eraseToAny()

    /// An `info: ` or `error: ` line with no place, Swift Build's failure
    /// line, or a footnote.
    static let stopper = Gen.frequency(
        (BuildOutputGen.classWeight, zip(Pick.element(of: stopperStarts), BuildOutputGen.text).map { $0 + $1 }),
        (BuildOutputGen.classWeight, Gen.always("error: Build failed")),
        (BuildOutputGen.classWeight, BuildOutputGen.footnote)
    )
    .map { BuildLineDraft(.stopper, text: $0, traits: []) }

    /// A `warning: ` line that is no diagnostic: SwiftPM's package form,
    /// the manifest compile's command line `-v` prints as one (U10, B8),
    /// or Swift Build's summary form at a place with no space.
    static let otherWarning = Gen.frequency(
        (BuildOutputGen.classWeight, zip(BuildOutputGen.word, BuildOutputGen.text).map { "warning: '\($0)': \($1)" }),
        (BuildOutputGen.classWeight, zip(BuildOutputGen.word, Pick.element(of: spacelessRoots), BuildOutputGen.text)
            .map { "warning: '\($0)': \($1)/usr/bin/swift-frontend -frontend -c \($2)" }),
        (BuildOutputGen.classWeight, zip(spacelessPlace, BuildOutputGen.text).map { "warning: \($0.text) \($1)" })
    )
    .map { BuildLineDraft(.otherWarning, text: $0, traits: []) }

    /// A plain line with a CSI or an OSC-8 link just before a Character
    /// that joins the escape's last scalar (B24).
    static let joinedEscape = zip(
        BuildOutputGen.word,
        Pick.element(of: BuildOutputGen.joiningControls),
        Pick.element(of: BuildOutputGen.joiningScalars),
        BuildOutputGen.word,
        Gen<Int>.value(in: joinedEscapes.indices)
    )
    .map { first, control, joining, last, kind in
        let joined = SuffixedText(first + control + joining + last)
        let escape = joinedEscapes[kind]((first + control).count)
        return BuildLineDraft(.plain(joined), text: joined.rendered, traits: [], escape: escape)
    }

    /// One line of a kind both files hold.
    static let line = Gen.frequency(
        (BuildOutputGen.classWeight, BuildOutputGen.plain),
        (BuildOutputGen.classWeight, structural),
        (BuildOutputGen.classWeight, stopper),
        (BuildOutputGen.classWeight, otherWarning),
        (BuildOutputGen.classWeight, BuildOutputGen.blank),
        (BuildOutputGen.fixedShapeWeight, joinedEscape)
    )
    .eraseToAny()
}

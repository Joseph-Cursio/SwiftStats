//
//  MacroCopies.swift
//  SwiftStatsCore
//
//  Tells which warnings of macro expansions the build also printed in the
//  source (issue 125). A macro repeats the code it was given, the argument
//  of `#expect` or the declaration it is attached to, so the compiler warns
//  of that code twice: where it was written, and in the expansion, whose
//  `expanded code originates here` note gives another place. A warning in
//  an expansion is a copy when a warning of the same ID and message is
//  placed in the code the macro was given.
//
//  The note's place says which code that is (Swift 6.4.4): just past a
//  `#macro(…)` call, the outermost for nested ones, or the declaration the
//  macro is attached to; for a macro that adds an extension, past the
//  outermost type around that; for one that adds members, the closing brace
//  of the type; or, for one that adds an accessor to a property with
//  braces, just past the opening one. At any other place nothing is a copy.
//
//  Two limits. A warning of code the macro itself wrote is taken for a copy
//  when the code found has one with the same ID and message. That code can
//  be more than the macro was given: the outermost type; the declaration a
//  `#macro(…)` call ends, when it may have a macro too; or the type, when
//  it may, whose closing brace is right after the member the macro is
//  attached to. And the argument of a macro that puts attributes on a
//  type's members, repeated in those attributes, isn't in the code found, a
//  member, so its copies stay.
//

import SwiftSyntax

/// The warnings a build printed in the source, to find their copies in
/// macro expansions.
struct MacroCopies {
    /// What a warning and its copy share.
    private struct Wording: Hashable {
        /// The file, relative to the package's root.
        let file: NFCPath
        /// The ID; nil when none was printed.
        let identifier: String?
        /// The message.
        let message: String
    }

    /// Where each warning placed in the source is.
    private let places: [Wording: [SourcePosition]]
    /// The files that hold the origin of an expansion with a warning.
    private let sources: [NFCPath: MacroOrigins]

    /// The copies among `warnings`, in the package's `files`; `path` gives
    /// the path from the package's root of a path the build printed, nil
    /// for one whose file isn't to be read, and `read` a file that isn't
    /// among `files`, such as one the configuration excludes.
    init(
        among warnings: [BuildDiagnostic],
        files: [ParsedFile],
        path: (String) -> NFCPath?,
        read: (NFCPath) -> ParsedFile?
    ) {
        var written: [Wording: [SourcePosition]] = [:]
        let origins = Set(warnings.compactMap(\.origin).compactMap { path($0.path) })
        for warning in warnings {
            if case .file(let place) = warning.location, let file = path(place.path), origins.contains(file) {
                let wording = Wording(file: file, identifier: warning.identifier, message: warning.message)
                written[wording, default: []].append(SourcePosition(line: place.line, column: place.column))
            }
        }
        places = written
        let needed = files.map { (NFCPath($0.path), $0) }.filter { origins.contains($0.0) }
        let known = Dictionary(needed) { first, _ in first }
        let wanted = Set(written.keys.map(\.file)).subtracting(known.keys).compactMap { file in
            read(file).map { (file, $0) }
        }
        sources = known.merging(wanted) { first, _ in first }.mapValues(MacroOrigins.init)
    }

    /// Whether `warning`, in a macro expansion originating in `file`, is
    /// also placed in the code the macro was given.
    func contains(_ warning: BuildDiagnostic, in file: NFCPath) -> Bool {
        guard case .macro = warning.location, let origin = warning.origin,
              let written = places[Wording(file: file, identifier: warning.identifier, message: warning.message)],
              let given = sources[file]?.code(
                  givenToMacroAt: SourcePosition(line: origin.line, column: origin.column)
              )
        else {
            return false
        }
        return written.contains { given.contains($0) }
    }
}

//
//  MacroSources.swift
//  SwiftStatsCore
//
//  The files that macro expansions with a warning originate in, to find
//  where code of theirs was written: `MacroCopies` asks for the code a macro
//  was given, and `written` for the code a macro repeated under a
//  `#sourceLocation` (issue 138).
//

/// The files that hold the origin of an expansion with a warning.
struct MacroSources {
    /// What two warnings of the same code share.
    private struct Wording: Hashable {
        /// The path of the file they originate in, as printed.
        let path: String
        /// The ID; nil when none was printed.
        let identifier: String?
        /// The message.
        let message: String
    }

    /// A warning in code a macro repeated, as the compiler prints it.
    private struct Printed: Hashable {
        /// Its place in the file the directive names.
        let place: SourcePosition
        /// Where the expansion originates.
        let origin: SourcePosition
        /// What it says, and of which file.
        let wording: Wording
        /// The line of the expansion it is in; nil when no picture shows it.
        /// Two warnings can be printed at one place, as those of a
        /// `willSet` and of the `didSet` a line below.
        var line: Int?

        /// The path of the file the expansion originates in.
        var path: String {
            wording.path
        }

        /// This one, with the line it is in left out.
        var withoutLine: Self {
            var other = self
            other.line = nil
            return other
        }

        /// `warning` as printed; nil when it isn't in such code.
        init?(_ warning: BuildDiagnostic) {
            guard case .file(let printed) = warning.location, let note = warning.origin else {
                return nil
            }
            place = SourcePosition(line: printed.line, column: printed.column)
            origin = SourcePosition(line: note.line, column: note.column)
            wording = Wording(path: note.path, identifier: warning.identifier, message: warning.message)
            line = warning.excerpt?.number
        }

        /// Whether this one comes before `other`, of the same wording.
        func precedes(_ other: Self) -> Bool {
            (place, origin, line ?? 0) < (other.place, other.origin, other.line ?? 0)
        }
    }

    /// The place a macro's expansion originates at.
    private struct Origin: Hashable {
        /// The file.
        let file: NFCPath
        /// The place in it.
        let place: SourcePosition
    }

    /// Each file's code.
    let origins: [NFCPath: MacroOrigins]
    /// The path from the package's root of a path the build printed; nil
    /// for one whose file isn't to be read.
    let path: (String) -> NFCPath?

    /// The files that `warnings` have an origin in, from the package's
    /// `files`; `path` gives the path from the package's root of a path the
    /// build printed, nil for one whose file isn't to be read, and `read` a
    /// file that isn't among `files`, such as one the configuration
    /// excludes.
    init(
        of warnings: [BuildDiagnostic],
        files: [ParsedFile],
        path: @escaping (String) -> NFCPath?,
        read: (NFCPath) -> ParsedFile?
    ) {
        let wanted = Set(warnings.compactMap(\.origin).compactMap { path($0.path) })
        let known = Dictionary(files.map { (NFCPath($0.path), $0) }) { first, _ in first }
        let found = wanted.compactMap { file in (known[file] ?? read(file)).map { (file, MacroOrigins($0)) } }
        origins = Dictionary(uniqueKeysWithValues: found)
        self.path = path
    }

    /// `warnings`, each where its code was written when a macro repeated the
    /// code under a `#sourceLocation`: the compiler prints such a warning as
    /// one in a file, but with the origin of an expansion. That is where the
    /// origin's file has the code pictured, in what the macro was given,
    /// else at the origin, like a warning of the macro's own code. Any other
    /// warning is as it was.
    func written(_ warnings: [BuildDiagnostic]) -> [BuildDiagnostic] {
        let places = places(of: warnings)
        return warnings.map { warning in
            guard let printed = Printed(warning) else {
                return warning
            }
            let place = places[printed] ?? places[printed.withoutLine] ?? printed.origin
            return BuildDiagnostic(
                severity: warning.severity,
                location: .file(BuildPlace(path: printed.path, line: place.line, column: place.column)),
                message: warning.message,
                identifier: warning.identifier,
                group: warning.group,
                origin: nil
            )
        }
    }

    /// Where the code of each of `warnings` that a macro repeated was
    /// written, those whose code isn't found left out. The copies of one
    /// warning, printed by several jobs, share a place. The picture of one
    /// can be broken by another job's lines, so the first place found for
    /// those printed at one place is also there without the expansion's line.
    ///
    /// Code that is there more than once has the same warning each time, so
    /// no two share a place while one is free. The line printed counts the
    /// line breaks the expansion added too, so it is never before the one in
    /// the source: each takes the last free place at or before it, else the
    /// first free. The code pictured of one can be part of another's, as a
    /// `willSet` that is the end of its `didSet`, so those that fit the
    /// fewest places choose first.
    private func places(of warnings: [BuildDiagnostic]) -> [Printed: SourcePosition] {
        var candidates: [Printed: [SourcePosition]] = [:]
        var given: [Origin: SquashedCode?] = [:]
        for warning in warnings {
            guard let printed = Printed(warning), let excerpt = warning.excerpt, candidates[printed] == nil,
                  let file = path(printed.path), let code = origins[file]
            else {
                continue
            }
            let origin = Origin(file: file, place: printed.origin)
            let text = given[origin] ?? code.text(givenToMacroAt: printed.origin)
            given[origin] = .some(text)
            let found = text.map { code.positions(of: excerpt, column: printed.place.column, in: $0) } ?? []
            if found.isEmpty == false {
                candidates[printed] = found
            }
        }
        var places: [Printed: SourcePosition] = [:]
        var taken: [Wording: Set<SourcePosition>] = [:]
        let ordered = candidates.sorted { one, other in
            one.value.count == other.value.count
                ? one.key.precedes(other.key)
                : one.value.count < other.value.count
        }
        for (printed, found) in ordered {
            let free = found.filter { taken[printed.wording]?.contains($0) != true }
            let open = free.isEmpty ? found : free
            let place = open.last { $0.line <= printed.place.line } ?? open[0]
            places[printed] = place
            places[printed.withoutLine] = places[printed.withoutLine] ?? place
            taken[printed.wording, default: []].insert(place)
        }
        return places
    }
}

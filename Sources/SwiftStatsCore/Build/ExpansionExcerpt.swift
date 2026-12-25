//
//  ExpansionExcerpt.swift
//  SwiftStatsCore
//
//  The code around a diagnostic in a macro's expansion, from the picture
//  the compiler prints after it (issue 138). A macro can repeat code it was
//  given under a `#sourceLocation`, as `@Observable` does with the body of a
//  `didSet`, and the compiler then places a diagnostic in it by that
//  directive: under a short name of the file (`Shop/Till.swift`), at the
//  expansion's column, and at a line that is wrong as soon as the expansion
//  breaks a line the source doesn't. The lines pictured are the expansion's
//  own, so they find the code in the source (`MacroOrigins`).
//
//  A picture is made of rows, each a line's number and text after a `|`,
//  or marks under one, such as `` `- warning: …``. An expansion's rows are
//  in a box in the row of the source it originates at, and each box around
//  a row puts one more `|` before it:
//
//      4 |     var coins = 0 { didSet { count(); sort() } }
//        +--- macro expansion @ObservationTracked ---
//        | 4 |         #sourceLocation(file: "Shop/Till.swift", line: 4)
//        | 5 |         count();
//        | 6 |         sort()
//        |   |         `- warning: result of call to 'sort()' is unused
//        +-------------------------------------------
//
//  A row with a `:` for the bar stands for lines left out, when a note is
//  far from the diagnostic. The picture ends at a blank line, unless it is
//  in the picture's copy of the diagnostic's own message; a line in it that
//  is no row is a note's second line, or another job's.
//

/// Lines of a macro's expansion, one of them a diagnostic's.
struct ExpansionExcerpt: Hashable, Sendable {
    /// One row of a picture.
    private enum Row {
        /// A box's first or last line, inside `depth` other boxes.
        case border(depth: Int)
        /// A line of code, inside `depth` boxes.
        case code(depth: Int, number: Int, text: String)
        /// Lines left out, inside `depth` boxes.
        case gap(depth: Int)
        /// Marks under a line of code, or no row at all.
        case marks
    }

    /// What starts the directive that says where code was written.
    private static let directive = "#sourceLocation(".unicodeScalars
    /// The marks that put a diagnostic at a place in the row above, as
    /// `BuildLineGrammar` has them.
    private static let marks = BuildLineGrammar.decorations.map { String($0) }

    /// The lines of the expansion shown around the diagnostic's, itself
    /// included, as far as the `#sourceLocation`s or the gaps around them.
    let lines: [String]
    /// The diagnostic's line in `lines`.
    let index: Int
    /// The number of that line in the expansion.
    let number: Int

    /// The excerpt in the picture `rows` starts with, of the diagnostic of
    /// `severity` whose message's first line is `message`, its suffixes
    /// still on it, with `continuation` lines after that; nil when no box in
    /// the picture has the diagnostic.
    init?(
        rows: some Sequence<String>,
        severity: BuildDiagnostic.Severity,
        message: Substring,
        continuation: Int
    ) {
        let echoes = Self.marks.map { Array("\($0)\(severity.rawValue): \(message)".utf8) }
        var picture: [Row] = []
        var marked: Int?
        var skipped = 0
        for printed in rows {
            if skipped > 0 {
                skipped -= 1
                continue
            }
            guard printed.contains(where: { $0.isWhitespace == false }),
                  BuildLineGrammar.isStructural(printed) || BuildLineGrammar.header(printed[...]) == nil
            else {
                break
            }
            let row = Self.row(printed)
            if case .marks = row {
                if marked == nil, echoes.contains(where: { printed.utf8.reversed().starts(with: $0.reversed()) }) {
                    marked = picture.indices.last
                    skipped = continuation
                }
                continue
            }
            picture.append(row)
        }
        guard let marked, case let .code(depth, number, text) = picture[marked], depth > 0 else {
            return nil
        }
        let before = Self.code(in: picture[..<marked].reversed(), depth: depth)
        lines = before.reversed() + [text] + Self.code(in: picture[(marked + 1)...], depth: depth)
        index = before.count
        self.number = number
    }

    /// The code of `rows` inside `depth` boxes, up to the box's border, a
    /// `#sourceLocation` or a gap.
    private static func code(in rows: some Sequence<Row>, depth: Int) -> [String] {
        var found: [String] = []
        for row in rows {
            switch row {
            case .border(let outer) where outer < depth:
                return found

            case .gap(let inner) where inner == depth:
                return found

            case let .code(inner, _, line) where inner == depth:
                if line.unicodeScalars.drop(while: \.properties.isWhitespace).starts(with: directive) {
                    return found
                }
                found.append(line)

            case .border, .code, .gap, .marks:
                continue
            }
        }
        return found
    }

    /// The row `text` is.
    private static func row(_ text: String) -> Row {
        var rest = text.unicodeScalars[...]
        var depth = 0
        while let bar = rest.firstIndex(of: "|"), rest[..<bar].allSatisfy({ $0 == " " || ("0"..."9").contains($0) }) {
            let digits = rest[..<bar].filter { $0 != " " }
            rest = rest[rest.index(after: bar)...]
            if digits.isEmpty == false {
                let code = Substring(rest.first == " " ? rest.dropFirst() : rest)
                return .code(depth: depth, number: Int(String(digits)) ?? 0, text: String(code))
            }
            depth += 1
        }
        let mark = rest.drop { $0 == " " }
        if mark.first == ":", mark.dropFirst().allSatisfy({ $0 == " " }) {
            return .gap(depth: depth)
        }
        return mark.starts(with: BuildLineGrammar.boxStart) ? .border(depth: depth) : .marks
    }
}

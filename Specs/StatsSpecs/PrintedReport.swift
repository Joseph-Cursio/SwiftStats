import Foundation
import Gherkin

/// The Markdown a command printed, by its headings. What isn't there fails:
/// read as empty, it would make a scenario on an empty list pass.
struct PrintedReport {
    /// A heading and what is below it, up to the next one of any level.
    struct Section {
        /// The heading's text.
        let title: String
        /// How many `#` it has.
        let level: Int
        /// The lines that aren't empty.
        var lines: [String] = []

        /// The section's text, its tables left out.
        var text: [String] {
            lines.filter { $0.hasPrefix("|") == false }
        }

        /// The cells of the table's line `line`, in which `\|` is a bar.
        private static func cells(_ line: String) -> [String] {
            let bar = "\u{1}"
            let parts = line.replacingOccurrences(of: "\\|", with: bar).components(separatedBy: "|")
            // Nothing is before the first bar or after the last.
            return parts.dropFirst().dropLast().map { part in
                part.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: bar, with: "|")
            }
        }

        /// The section's one table, or a failure saying what is there
        /// instead.
        func table() throws -> Table {
            let runs = lines.split { $0.hasPrefix("|") == false }
            guard let rows = runs.first, runs.count == 1 else {
                throw StepFailure("There are \(runs.count) tables under \"\(title)\", not one. It says:\n"
                    + text.joined(separator: "\n"))
            }
            // The row below the header only draws the table.
            let body = rows.dropFirst().dropFirst().map { Self.cells($0) }
            return try Table(title: title, header: Self.cells(rows[rows.startIndex]), rows: body)
        }
    }

    /// A printed table, its functions by their names alone.
    struct Table {
        /// A function as a report writes it: a code span of its key, then
        /// its file and line in some tables. Its name is captured, and in
        /// one inside another function, the inner one's. An initialiser or
        /// an accessor has none, so it doesn't match.
        nonisolated(unsafe) private static let function =
            /`(?:[^`]*(?:::| \/ ))?(?:\w+ )*func ([^ (<`]+|[^ (`]+)(?:(?! \/ )[^`])*`(?: \([^()]+\.swift(?::\d+)?\))?/

        /// The heading it is under.
        private let title: String
        /// Its columns.
        private let header: [String]
        /// Its rows, as printed.
        private let printed: [[String]]
        /// Its rows, with each function's name in the place of its key.
        private let rows: [[String]]

        /// A table under `title`. Two functions of one name would read as
        /// the same one, so they fail.
        init(title: String, header: [String], rows printed: [[String]]) throws {
            self.title = title
            self.header = header
            self.printed = printed
            rows = printed.map { row in row.map { $0.replacing(Self.function) { $0.output.1 } } }
            var keys: [Substring: Substring] = [:]
            for match in printed.joined().flatMap({ $0.matches(of: Self.function) }) {
                let key = keys.updateValue(match.output.0, forKey: match.output.1) ?? match.output.0
                try expect(
                    key == match.output.0,
                    "Two functions under \"\(title)\" are called \(match.output.1): give them different names."
                )
            }
        }

        /// Whether the row at `index` is about a function, an initialiser
        /// or an accessor, by its first column: a code span, unlike the rows
        /// about a module or the project.
        private func isAboutFunction(_ index: Int) -> Bool {
            printed[index].first?.hasPrefix("`") == true
        }

        /// The cells of `columns` in every row, or in those about a
        /// function.
        func cells(of columns: [String], functionsOnly: Bool) throws -> [[String]] {
            let places = try columns.map { column in
                guard let place = header.firstIndex(of: column) else {
                    let known = header.joined(separator: ", ")
                    throw StepFailure("The table under \"\(title)\" has no column \"\(column)\". It has \(known).")
                }
                return place
            }
            return rows.indices.filter { functionsOnly == false || isAboutFunction($0) }.map { index in
                places.map { rows[index][$0] }
            }
        }
    }

    /// Its sections, in order.
    let sections: [Section]

    /// Reads `text`, all a command printed.
    init(_ text: String) {
        var found: [Section] = []
        for line in text.split(separator: "\n").map(String.init) {
            if let heading = line.wholeMatch(of: /(#+) (.+)/) {
                found.append(Section(title: String(heading.output.2), level: heading.output.1.count))
            } else if found.isEmpty == false {
                found[found.count - 1].lines.append(line)
            }
        }
        sections = found
    }

    /// The one section headed `title`.
    func section(_ title: String) throws -> Section {
        let found = sections.filter { $0.title == title }
        guard let section = found.first, found.count == 1 else {
            throw StepFailure("There are \(found.count) sections called \"\(title)\", not one. There are: "
                + sections.map(\.title).joined(separator: ", "))
        }
        return section
    }
}

import Foundation
import Gherkin
import SwiftParser
import SwiftSyntax

/// The Swift files of a scenario's package on disk, and the lines its commits
/// add to functions there.
struct PackageSources {
    /// A Swift file.
    private struct File {
        /// Its path in the package's folder.
        let path: String
        /// What it holds.
        let text: String
    }

    /// Spaces before a line of a function's body, beyond the function's own.
    private static let indentation = 4

    /// The package's repository.
    let repository: StoryRepository
    /// How many lines the commits wrote, so that no two are the same.
    private var lines = 0
    /// The line the commits last added to each function.
    private var added: [String: String] = [:]

    /// The package's manifest: a target for each folder there is in
    /// `Sources`, and a test target for each in `Tests`.
    var manifest: String {
        let targets = [("Sources", ".target"), ("Tests", ".testTarget")].flatMap { folder, kind in
            let path = repository.root.appendingPathComponent(folder).path
            let names = (try? FileManager.default.contentsOfDirectory(atPath: path)) ?? []
            return names.sorted().map { "        \(kind)(name: \"\($0)\")" }
        }
        return """
            // swift-tools-version: 6.0
            import PackageDescription
            let package = Package(
                name: "Package",
                targets: [
            \(targets.joined(separator: ",\n"))
                ]
            )

            """
    }

    /// The files of the package in `repository`.
    init(repository: StoryRepository) {
        self.repository = repository
    }

    /// Puts a new line first in the body of the function `name`.
    mutating func addLine(to name: String) throws {
        let line = nextLine()
        let places = try files().flatMap { file in
            let finder = FunctionFinder(name)
            finder.walk(Parser.parse(source: file.text))
            return finder.bodies.map { (file: file, body: $0) }
        }
        guard let place = places.first, places.count == 1 else {
            throw StepFailure("The package has \(places.count) functions \(name)() to change, not one.")
        }
        var bytes = Array(place.file.text.utf8)
        try expect(
            bytes[place.body.offset...].first == UInt8(ascii: "\n"),
            "\(name)() needs a line break after its brace, for a commit to add a line there."
        )
        let indent = String(repeating: " ", count: place.body.indent + Self.indentation)
        bytes.insert(contentsOf: Array("\n\(indent)\(line)".utf8), at: place.body.offset)
        try repository.write([place.file.path: String(bytes: bytes, encoding: .utf8) ?? ""], in: repository.root)
        added[name] = line
    }

    /// Writes a new line in the place of the one last added to the function
    /// `name`.
    mutating func rewriteLine(of name: String) throws {
        let line = nextLine()
        try replaceLine(of: name, with: line)
        added[name] = line
    }

    /// Takes the line last added to the function `name` out of it.
    mutating func removeLine(of name: String) throws {
        try replaceLine(of: name, with: nil)
        added[name] = nil
    }

    /// A line of code no other commit writes. It adds no complexity.
    private mutating func nextLine() -> String {
        lines += 1
        return "let edit\(lines) = \(lines)"
    }

    /// Writes `line` in the place of the one last added to the function
    /// `name`, or takes that out when `line` is nil.
    private func replaceLine(of name: String, with line: String?) throws {
        guard let old = added[name], let file = try files().first(where: { $0.text.contains(old) }) else {
            throw StepFailure("No commit added a line to \(name)() that is still there.")
        }
        let kept = file.text.components(separatedBy: "\n").compactMap { text -> String? in
            text.trimmingCharacters(in: .whitespaces) == old
                ? line.map { text.replacingOccurrences(of: old, with: $0) } : text
        }
        try repository.write([file.path: kept.joined(separator: "\n")], in: repository.root)
    }

    /// The package's Swift files.
    private func files() throws -> [File] {
        try ["Sources", "Tests"].flatMap { folder in
            let paths = FileManager.default.enumerator(atPath: repository.root.appendingPathComponent(folder).path)
            let swift = (paths?.compactMap { $0 as? String } ?? []).filter { $0.hasSuffix(".swift") }
            return try swift.map { path in
                let file = repository.root.appendingPathComponent("\(folder)/\(path)")
                return File(path: "\(folder)/\(path)", text: try String(contentsOf: file, encoding: .utf8))
            }
        }
    }
}

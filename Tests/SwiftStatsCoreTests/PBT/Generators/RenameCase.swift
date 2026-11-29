//
//  RenameCase.swift
//  SwiftStatsCoreTests
//
//  P4.12's input (design §4.2): a function, as decisions, renamed from
//  `original` to `renamed` between two versions of one file that are
//  otherwise the same: its body's statements, how the body is laid out,
//  where the function is declared, and functions beside it that keep
//  their names. Both versions lay the body out alike, so the record has
//  the same body lines on both sides, whichever side a matcher reads
//  them from (B19, decision U7, is still open). The expected outcome is
//  read from the body's text, not from a record: the body is one
//  stripped line when every token between its braces is on one line.
//

import Testing

/// A function renamed between two versions of a file.
struct RenameCase: Sendable, CustomTestStringConvertible {
    /// How the body is laid out.
    enum Layout: Hashable, Sendable, CaseIterable {
        /// `{ a; b }`, on the declaration's line.
        case inline
        /// Each statement on a line of its own between the braces' lines.
        case perLine
        /// `{`, then `a; b` on one line, then `}`: three lines.
        case threeLines
    }

    /// Where the function is declared.
    enum Place: Hashable, Sendable, CaseIterable {
        /// At file scope.
        case file
        /// Among a struct's members.
        case member
        /// At file scope, `private`, so its key holds the file.
        case privateFile
        /// Among an enum's members, `static`.
        case staticMember
    }

    /// The statements a body draws from, simplest first: two of one line,
    /// one over two lines, and a string.
    static let statements = ["print(1)", "_ = [2, 3].count", "_ = 4 +\n        5", "print(\"six\")"]
    /// The first literal a bystander's body holds, past every literal of
    /// `statements`, so no bystander shares the function's body hash.
    static let bystanderBase = 100
    /// The name before the rename.
    static let originalName = "original"
    /// The name after it.
    static let renamedName = "renamed"

    /// The indices into `statements` of the body's statements, in order.
    let picks: [Int]
    /// How the body is laid out.
    let layout: Layout
    /// Where the function is declared.
    let place: Place
    /// How many functions beside it keep their names.
    let bystanders: Int

    /// The body's text, braces included.
    var body: String {
        let lines = picks.map { Self.statements[$0] }
        switch layout {
        case .inline:
            return "{ " + lines.joined(separator: "; ") + " }"

        case .perLine:
            return "{\n" + lines.map { "    " + $0 }.joined(separator: "\n") + "\n}"

        case .threeLines:
            return "{\n    " + lines.joined(separator: "; ") + "\n}"
        }
    }

    /// Whether the body, braces aside, is more than one stripped line: some
    /// line between the braces other than the first holds a token.
    var isMultiLine: Bool {
        let inner = body.dropFirst().dropLast()
        return inner.split(separator: "\n").filter { $0.contains { $0.isWhitespace == false } }.count > 1
    }

    /// The file before the rename.
    var oldSource: String {
        source(named: Self.originalName)
    }

    /// The file after it.
    var newSource: String {
        source(named: Self.renamedName)
    }

    /// The layout, the place, the statements and the bystanders.
    var testDescription: String {
        let drawn = picks.map { Self.statements[$0].debugDescription }.joined(separator: ", ")
        return "\(layout) body of [\(drawn)], declared \(place), beside \(bystanders) others"
    }

    /// The file with the function named `name`, after its bystanders.
    func source(named name: String) -> String {
        let others = (0..<bystanders).map { "func keep\($0)() { _ = \(Self.bystanderBase + $0) }\n" }.joined()
        switch place {
        case .file:
            return others + "func \(name)() \(body)\n"

        case .member:
            return others + "struct Holder {\nfunc \(name)() \(body)\n}\n"

        case .privateFile:
            return others + "private func \(name)() \(body)\n"

        case .staticMember:
            return others + "enum Holder {\nstatic func \(name)() \(body)\n}\n"
        }
    }
}

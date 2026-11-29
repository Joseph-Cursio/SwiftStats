//
//  RenameGen.swift
//  SwiftStatsCoreTests
//
//  A function renamed between two versions of a file, for P4.12 (design
//  §4.2): one to three statements, a layout, a place and up to two
//  bystanders, drawn as decisions (`RenameCase`). The layouts give one
//  stripped line inline and over three lines, and several when the
//  statements go on lines of their own or one statement spans two lines.
//

import PropertyBased

/// Generators of a function renamed between two versions of a file.
enum RenameGen {
    /// How many statements a body draws (assumed: enough for several
    /// lines, few enough to read when shrunk).
    static let statementCount = 1...3
    /// How many bystanders a file draws (assumed).
    static let bystanderCount = 0...2

    /// What the meta-test and P4.12's tally count when the body is one
    /// stripped line.
    static let oneLine = "a body of one stripped line"
    /// What they count when it is more.
    static let severalLines = "a body of several stripped lines"
    /// What they count when a one-line body is laid out over three lines,
    /// the case of M2's bug: its braces on lines of their own, as the
    /// three-line layout always puts them and the line-per-statement
    /// layout does for one statement.
    static let oneLineOverThree = "one stripped line over three lines"

    /// A renamed function.
    static let cases = zip(
        Gen<Int>.value(in: RenameCase.statements.indices).array(of: statementCount),
        Pick.element(of: [RenameCase.Layout.inline, .threeLines, .perLine]),
        Pick.element(of: [RenameCase.Place.file, .member, .privateFile, .staticMember]),
        Gen<Int>.value(in: bystanderCount)
    )
    .map { picks, layout, place, bystanders in
        RenameCase(picks: picks, layout: layout, place: place, bystanders: bystanders)
    }

    /// The classes `rename` falls in, for the meta-test and P4.12's tally:
    /// one stripped line or several, one line over three, its layout and
    /// its place.
    static func labels(of rename: RenameCase) -> [String] {
        var labels = [rename.isMultiLine ? severalLines : oneLine, "layout: \(rename.layout)", "place: \(rename.place)"]
        if rename.isMultiLine == false, rename.layout != .inline {
            labels.append(oneLineOverThree)
        }
        return labels.sorted()
    }
}

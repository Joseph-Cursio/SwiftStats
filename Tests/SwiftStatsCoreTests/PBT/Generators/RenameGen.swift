//
//  RenameGen.swift
//  SwiftStatsCoreTests
//
//  A function renamed between two versions of a file, for P4.12 (design
//  §4.2): one to three statements, a layout, a place, up to two
//  bystanders and a twin, drawn as decisions (`RenameCase`). The layouts
//  give one stripped line inline and over three lines, and several when
//  the statements go on lines of their own or one statement spans two
//  lines. A twin shares the body, so it decides whether the body hash is
//  held once on each side: a function twin removed, added or renamed
//  blocks the pair, one kept by key doesn't, and an initialiser twin, of
//  another kind, never does. Twins are functions two times in three, so
//  each planted defect of `FamilyMatcher`'s uniqueness checks (a hash
//  held twice on one side) is drawn often enough.
//

import PropertyBased

/// Generators of a function renamed between two versions of a file.
enum RenameGen {
    /// How many statements a body draws (assumed: enough for several
    /// lines, few enough to read when shrunk).
    static let statementCount = 1...3
    /// How many bystanders a file draws (assumed).
    static let bystanderCount = 0...2
    /// What a twin is, functions two times in three.
    static let twinKinds: [RenameCase.TwinKind] = [.function, .function, .initializer]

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
    /// What they count when a body of several stripped lines would pair
    /// but a twin of its kind holds its hash too, on one side or both.
    static let twinBlocks = "a pair a function twin blocks"
    /// What they count when a body of several stripped lines pairs beside
    /// a twin of another kind that is removed, added or renamed, which a
    /// matcher ignoring kinds would count.
    static let otherKindTwin = "a pair beside an initialiser twin"

    /// A renamed function.
    static let cases = zip(
        Gen<Int>.value(in: RenameCase.statements.indices).array(of: statementCount),
        Pick.element(of: [RenameCase.Layout.inline, .threeLines, .perLine]),
        Pick.element(of: [RenameCase.Place.file, .member, .privateFile, .staticMember]),
        Gen<Int>.value(in: bystanderCount),
        Pick.element(of: [RenameCase.Twin.absent, .removed, .added, .kept, .swapped]),
        Pick.element(of: twinKinds)
    )
    .map { picks, layout, place, bystanders, twin, twinKind in
        RenameCase(picks: picks, layout: layout, place: place, bystanders: bystanders, twin: twin, twinKind: twinKind)
    }

    /// The classes `rename` falls in, for the meta-test and P4.12's tally:
    /// one stripped line or several, one line over three, its layout, its
    /// place, its twin, and a pair a twin blocks or sits beside.
    static func labels(of rename: RenameCase) -> [String] {
        var labels = [
            rename.isMultiLine ? severalLines : oneLine,
            "layout: \(rename.layout)",
            "place: \(rename.place)",
            rename.twin == .absent ? "twin: absent" : "twin: \(rename.twinKind) \(rename.twin)"
        ]
        if rename.isMultiLine == false, rename.layout != .inline {
            labels.append(oneLineOverThree)
        }
        if rename.isMultiLine, rename.twinBlocksPair {
            labels.append(twinBlocks)
        }
        if rename.isMultiLine, rename.twinKind == .initializer, [.removed, .added, .swapped].contains(rename.twin) {
            labels.append(otherKindTwin)
        }
        return labels.sorted()
    }
}

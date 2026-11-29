//
//  RenameGen.swift
//  SwiftStatsCoreTests
//
//  A function renamed between two versions of a file, for P4.12 (design
//  §4.2): up to three statements, a layout, a place, up to two
//  bystanders, a twin and maybe a decoy, drawn as decisions
//  (`RenameCase`). The layouts give one stripped line inline and over
//  three lines, and several when the statements go on lines of their own
//  or one statement spans two lines; no statement gives an empty body, of
//  no stripped line, which never pairs. A twin shares the body, so it
//  decides whether the body hash is held once on each side: a function
//  twin removed, added or renamed blocks the pair, one kept by key
//  doesn't, and an initialiser twin, of another kind, never does. Twins
//  are functions two times in three, so each planted defect of
//  `FamilyMatcher`'s uniqueness checks (a hash held twice on one side) is
//  drawn often enough. A decoy, drawn half the time, pairs by its own
//  body hash beside the renamed function.
//

import PropertyBased

/// Generators of a function renamed between two versions of a file.
enum RenameGen {
    /// How many statements a body draws (assumed: enough for several
    /// lines, few enough to read when shrunk; none gives an empty body).
    static let statementCount = 0...3
    /// How many bystanders a file draws (assumed).
    static let bystanderCount = 0...2
    /// What a twin is, functions two times in three.
    static let twinKinds: [RenameCase.TwinKind] = [.function, .function, .initializer]

    /// What the meta-test and P4.12's tally count when the body is one
    /// stripped line.
    static let oneLine = "a body of one stripped line"
    /// What they count when the body holds no statement, so no stripped
    /// line, which a matcher reading `bodyLines != 1` would pair.
    static let noLine = "a body of no stripped line"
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
    /// What they count when a decoy is renamed beside the function, whose
    /// pair a matcher ignoring the body hash's value would lose.
    static let decoyPair = "a decoy pair"
    /// What they count when the decoy pairs and the renamed function
    /// doesn't, whose removed and added families a matcher confusing
    /// which families it paired would drop.
    static let decoyBesideUnpaired = "a decoy pair beside an unpaired rename"

    /// A renamed function.
    static let cases = zip(
        Gen<Int>.value(in: RenameCase.statements.indices).array(of: statementCount),
        Pick.element(of: [RenameCase.Layout.inline, .threeLines, .perLine]),
        Pick.element(of: [RenameCase.Place.file, .member, .privateFile, .staticMember]),
        Gen<Int>.value(in: bystanderCount),
        Pick.element(of: [RenameCase.Twin.absent, .removed, .added, .kept, .swapped]),
        Pick.element(of: twinKinds),
        Pick.element(of: [false, true])
    )
    .map { picks, layout, place, bystanders, twin, twinKind, decoy in
        RenameCase(
            picks: picks,
            layout: layout,
            place: place,
            bystanders: bystanders,
            twin: twin,
            twinKind: twinKind,
            decoy: decoy
        )
    }

    /// The classes `rename` falls in, for the meta-test and P4.12's tally:
    /// no stripped line, one or several, one line over three, its layout,
    /// its place, its twin, a pair a twin blocks or sits beside, and a
    /// decoy pair, beside an unpaired rename or not.
    static func labels(of rename: RenameCase) -> [String] {
        var labels = [
            rename.picks.isEmpty ? noLine : rename.isMultiLine ? severalLines : oneLine,
            "layout: \(rename.layout)",
            "place: \(rename.place)",
            rename.twin == .absent ? "twin: absent" : "twin: \(rename.twinKind) \(rename.twin)"
        ]
        if rename.picks.isEmpty == false, rename.isMultiLine == false, rename.layout != .inline {
            labels.append(oneLineOverThree)
        }
        if rename.isMultiLine, rename.twinBlocksPair {
            labels.append(twinBlocks)
        }
        if rename.isMultiLine, rename.twinKind == .initializer, [.removed, .added, .swapped].contains(rename.twin) {
            labels.append(otherKindTwin)
        }
        if rename.decoy {
            labels.append(decoyPair)
        }
        if rename.decoy, rename.pairsRenamed == false {
            labels.append(decoyBesideUnpaired)
        }
        return labels.sorted()
    }
}

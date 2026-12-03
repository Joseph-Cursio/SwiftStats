//
//  RenameGen.swift
//  SwiftStatsCoreTests
//
//  A function renamed between two versions of a file, for P4.12 (design
//  §4.2): up to three statements, a layout, half the time another layout
//  after the rename, a place, up to two bystanders, a twin and maybe a
//  decoy, drawn as decisions (`RenameCase`). The layouts give one
//  stripped line inline and over three lines, and several when the
//  statements go on lines of their own or one statement spans two lines;
//  the flat layout gives one always, so a statement spanning two lines
//  laid out flat on one side and not on the other gives one stripped
//  line on one side and several on the other under one body hash; no
//  statement gives an empty body, of no stripped line, which never pairs. A twin shares the body, so it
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
    /// How the two sides' layouts are chosen from a drawn layout.
    enum LayoutChoice: Sendable {
        /// Flat after the rename, the drawn layout before.
        case flatAfter
        /// Flat before the rename, the drawn layout after.
        case flatBefore
        /// The drawn layout before, this one after.
        case other(RenameCase.Layout)
        /// The drawn layout on both sides.
        case same

        /// The layouts before and after a rename, given the drawn
        /// `layout`; a flat side's other side is inline when `layout` is
        /// flat itself.
        func layouts(from layout: RenameCase.Layout) -> (RenameCase.Layout, RenameCase.Layout) {
            let other = layout == .flat ? RenameCase.Layout.inline : layout
            switch self {
            case .flatAfter:
                return (other, .flat)

            case .flatBefore:
                return (.flat, other)

            case let .other(drawn):
                return (layout, drawn)

            case .same:
                return (layout, layout)
            }
        }
    }

    /// How many statements a body draws (assumed: enough for several
    /// lines, few enough to read when shrunk; none gives an empty body).
    static let statementCount = 0...3
    /// How many bystanders a file draws (assumed).
    static let bystanderCount = 0...2
    /// What a twin is, functions two times in three.
    static let twinKinds: [RenameCase.TwinKind] = [.function, .function, .initializer]
    /// The layouts a side draws.
    static let layouts: [RenameCase.Layout] = [.inline, .threeLines, .perLine, .flat]
    /// Weight of a body laid out alike on both sides (assumed).
    static let sameLayoutWeight = 2.0
    /// Weight of a body whose layout after the rename is drawn again.
    static let redrawnLayoutWeight = 1.0
    /// Weight of a body laid out flat on one side, before or after the
    /// rename, and in a drawn layout on the other, each (assumed), so one
    /// stripped line on one side and several on the other under one body
    /// hash comes up.
    static let flatSideWeight = 1.0

    /// What the meta-test and P4.12's tally count when the body is one
    /// stripped line on a side.
    static let oneLine = "a body of one stripped line"
    /// What they count when the body holds no statement, so no stripped
    /// line, which a matcher reading `bodyLines != 1` would pair.
    static let noLine = "a body of no stripped line"
    /// What they count when it is more on both sides.
    static let severalLines = "a body of several stripped lines"
    /// What they count when the body is one stripped line before the
    /// rename and several after, under one body hash no twin blocks: a
    /// matcher reading only the new side's body lines would pair it.
    static let oneThenSeveral = "one stripped line before, several after"
    /// What they count when it is several before and one after, likewise:
    /// a matcher reading only the old side's would pair it.
    static let severalThenOne = "several stripped lines before, one after"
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

    /// How the two sides' layouts are chosen, given a drawn layout.
    static let layoutChoice = Gen.frequency(
        (sameLayoutWeight, Gen.always(LayoutChoice.same).eraseToAny()),
        (flatSideWeight, Gen.always(LayoutChoice.flatBefore).eraseToAny()),
        (flatSideWeight, Gen.always(LayoutChoice.flatAfter).eraseToAny()),
        (redrawnLayoutWeight, Pick.element(of: layouts).map(LayoutChoice.other).eraseToAny())
    )

    /// A renamed function.
    static let cases = zip(
        Gen<Int>.value(in: RenameCase.statements.indices).array(of: statementCount),
        zip(Pick.element(of: layouts), layoutChoice),
        Pick.element(of: [RenameCase.Place.file, .member, .privateFile, .staticMember]),
        Gen<Int>.value(in: bystanderCount),
        Pick.element(of: [RenameCase.Twin.absent, .removed, .added, .kept, .swapped]),
        Pick.element(of: twinKinds),
        Pick.element(of: [false, true])
    )
    .map { picks, drawn, place, bystanders, twin, twinKind, decoy in
        let sides = drawn.1.layouts(from: drawn.0)
        return RenameCase(
            picks: picks,
            layout: sides.0,
            newLayout: sides.1,
            place: place,
            bystanders: bystanders,
            twin: twin,
            twinKind: twinKind,
            decoy: decoy
        )
    }

    /// The classes `rename` falls in, for the meta-test and P4.12's tally:
    /// no stripped line, one on a side or several on both, one line on
    /// one side only, one line over three, its layout before the rename,
    /// its place, its twin, a pair a twin blocks or sits beside, and a
    /// decoy pair, beside an unpaired rename or not.
    static func labels(of rename: RenameCase) -> [String] {
        var labels = [
            rename.picks.isEmpty ? noLine : rename.isMultiLine ? severalLines : oneLine,
            "layout: \(rename.layout)",
            "place: \(rename.place)",
            rename.twin == .absent ? "twin: absent" : "twin: \(rename.twinKind) \(rename.twin)"
        ]
        let before = rename.isMultiLine(laidOut: rename.layout)
        let after = rename.isMultiLine(laidOut: rename.newLayout)
        if rename.picks.isEmpty == false, before == false, [.threeLines, .perLine].contains(rename.layout) {
            labels.append(oneLineOverThree)
        }
        if rename.sameHash, rename.twinBlocksPair == false, before != after {
            labels.append(before ? severalThenOne : oneThenSeveral)
        }
        let wouldPair = rename.isMultiLine && rename.sameHash
        if wouldPair, rename.twinBlocksPair {
            labels.append(twinBlocks)
        }
        if wouldPair, rename.twinKind == .initializer, [.removed, .added, .swapped].contains(rename.twin) {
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

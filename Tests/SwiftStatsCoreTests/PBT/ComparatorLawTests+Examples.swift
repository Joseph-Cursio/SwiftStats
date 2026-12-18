//
//  ComparatorLawTests+Examples.swift
//  SwiftStatsCoreTests
//
//  Beside the comparators' walk: `textPrecedes` against the two orders it
//  is made of, the laws' own check on relations whose broken laws are
//  known, and three planted defects.
//

@testable import SwiftStatsCore
import Testing

extension ComparatorLawTests {
    @Test("textPrecedes is NFC's order where two texts' NFC differs, and code point order where they are one text")
    func textsByNormalFormThenCodePoints() {
        var tied = 0
        for first in OrderKeySets.texts {
            for second in OrderKeySets.texts {
                let isBefore = FunctionCouplingMapper.textPrecedes(first, second)
                let expected = first == second ? CodePointOrder.precedes(first, second) : NFC.precedes(first, second)
                tied += first == second && first.unicodeScalars.elementsEqual(second.unicodeScalars) == false ? 1 : 0

                #expect(isBefore == expected, "\(PBTTrace.ascii("\(first), \(second)"))")
            }
        }
        // Both orders of two spellings: three texts have two, two have three.
        #expect(tied == 18)
    }

    @Test("each law is seen broken: what an order and five other relations on three numbers break is exactly known")
    func eachLawIsSeenBroken() {
        let relations: [(before: @Sendable (Int, Int) -> Bool, laws: [Law])] = [
            ({ $0 < $1 }, []),
            ({ $0 <= $1 }, [.irreflexive, .stated]),
            ({ $0 != $1 }, [.asymmetric, .transitive, .stated]),
            // Each before the next, and the last before the first.
            ({ ($0 + 1) % 3 == $1 }, [.transitive, .stated]),
            ({ _, _ in false }, [.ties, .stated]),
            ({ $0 > $1 }, [.stated])
        ]
        for (before, laws) in relations {
            let comparator = Comparator("numbers", [0, 1, 2], { [.number($0)] }, .codePoints, before)

            #expect(Self.broken(comparator).map(\.law) == laws)
        }
    }

    @Test("a planted defect fails the laws: a warning's line compared with != for <")
    func lineNotEqualDetected() {
        let planted = Comparator(
            "Problem",
            OrderKeySets.problems,
            OrderKeySets.parts,
            .normalFormThenCodePoints
        ) { first, second in
            let isSameFile = first.file.unicodeScalars.elementsEqual(second.file.unicodeScalars)
            return isSameFile && first.line != second.line || FunctionCouplingMapper.Problem.precedes(first, second)
        }
        PlantedDefect.expectDetected("a line compared with !=", sourceLocation: #_sourceLocation) {
            Self.checkLaws(planted)
        }
    }

    @Test("a planted defect fails the laws: two spellings of one text left tied")
    func tieLeftDetected() {
        let planted = Comparator(
            "textPrecedes",
            OrderKeySets.texts,
            OrderKeySets.parts,
            .normalFormThenCodePoints
        ) { NFC.precedes($0, $1) }
        PlantedDefect.expectDetected("no tie-break", sourceLocation: #_sourceLocation) {
            Self.checkLaws(planted)
        }
    }

    @Test("a planted defect fails the laws: a count's side compared before its family")
    func sideBeforeFamilyDetected() {
        let planted = Comparator(
            "CrossCheckCount",
            OrderKeySets.counts,
            OrderKeySets.parts,
            .codePoints
        ) { first, second in
            let ranks = [first, second].map { [$0.kind.rank, CrossCheckSide.rank($0.side), $0.family?.rank ?? 0] }
            return ranks[0].lexicographicallyPrecedes(ranks[1])
        }
        PlantedDefect.expectDetected("side before family", sourceLocation: #_sourceLocation) {
            Self.checkLaws(planted)
        }
    }
}

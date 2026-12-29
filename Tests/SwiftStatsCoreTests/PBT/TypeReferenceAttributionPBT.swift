import PropertyBased
@testable import SwiftStatsCore
import Testing

/// Properties of what is credited to one syntax edge,
/// `TypeReferenceAttribution.Credit` (M7b design §2.4; M7b PBT round 2):
/// references added one by one, in two orders (`CreditAddGen`),
/// give the same counts and the same first place, the least by file and
/// offset. Which references are credited, and to which edge, is the
/// syntax coupling's (`SyntaxDraftPBT`). Examples and the planted defects'
/// meta-tests are in `+Examples`.
@Suite("Type reference credits: properties", .tags(.pbt))
struct TypeReferenceAttributionPBT {
    /// The base runs. The rarest required class, the least place twice,
    /// comes in 134 of `CreditAddGenTests`' 1,000 draws. With the margin of
    /// a half that asks for ln(10^-6) / ln(1 - 0.134 / 1.5), 148 runs. A run
    /// costs microseconds, so there are twice as many.
    static let creditRuns = 300

    /// What one order's credit is, in words, for a report.
    static func told(_ credit: TypeReferenceAttribution.Credit) -> String {
        "\(credit.references) references, \(credit.aliases) aliases, \(credit.conditional) conditional, first "
            + (credit.first.map { "\($0.file):\($0.offset)" } ?? "nil")
    }

    /// Whether `credits`, one for each of the two orders of `drawn`, hold
    /// the number of references, of aliases and of conditional ones, and
    /// the least place. Both are held to the same values, so they are equal
    /// too. Records an issue for each law that fails.
    static func checkCredits(_ credits: [TypeReferenceAttribution.Credit], of drawn: CreditAddGen.Drawn) -> Bool {
        let least = CreditAddGen.least(of: drawn.adds)
        let laws = zip(["in the first order", "in the second order"], credits).flatMap { order, credit in
            [
                (credit.references == drawn.adds.count, "miscounts the references \(order): \(told(credit))"),
                (
                    credit.aliases == drawn.adds.count(where: \.isAlias),
                    "miscounts the aliases \(order): \(told(credit))"
                ),
                (
                    credit.conditional == drawn.adds.count(where: \.isConditional),
                    "miscounts the conditional ones \(order): \(told(credit))"
                ),
                (
                    CreditAddGen.isSame(credit.first, least),
                    "takes another first place \(order): \(told(credit)), not "
                        + (least.map { "\($0.file):\($0.offset)" } ?? "nil")
                )
            ]
        }
        return FunctionIdentityPBT.holds(
            laws + [(credits.count == 2, "gives \(credits.count) credits for two orders")],
            subject: "crediting references"
        )
    }

    /// Invariant: whatever order an edge's references are added in, its
    /// credit counts them, those through an alias and those in an `#if`,
    /// and its first place is the least of theirs, by the file's code
    /// points and then by offset, nil when none has a place.
    /// Why it holds: M7b design §2.4, and the header of
    /// `TypeReferenceAttribution` ("The edge's first position is its first
    /// positioned reference by file in code point order, then offset. A
    /// reference inside an `#if` counts as a conditional one too").
    /// Why it might not: no legitimate exception. A place comes with
    /// 0.75 of the references, and they are at most seven (assumed).
    /// Oracle: postconditions (counts, and a least place found here with a
    /// comparison written here); shares: nothing but the `Place` type;
    /// `Place.precedes` isn't called, and `ComparatorLawTests` walks it;
    /// planted defects: the last reference's place kept and a conditional
    /// reference counted as an alias (meta-tests), the first reference's
    /// place kept, files compared in form C, offsets compared alone, and a
    /// reference without a place not counted as conditional.
    /// Tier: Strict (stop-ship).
    @Test(
        "an edge's references give one credit in any order: their counts, and the least of their places",
        .timeLimit(PBTBudget.timeLimit)
    )
    func creditFoldIsOrderFree() async {
        let latch = FirstFailureLatch()
        let tally = AntecedentTally()
        await propertyCheck(count: PBTBudget.runs(Self.creditRuns), input: CreditAddGen.drawn) { drawn in
            PBTTrace.note(drawn)
            CreditAddGen.labels(of: drawn).forEach(tally.fire)
            let credits = [drawn.adds, drawn.reordered].map { adds in
                var credit = TypeReferenceAttribution.Credit()
                for add in adds {
                    credit.add(isAlias: add.isAlias, isConditional: add.isConditional, at: add.place)
                }
                return credit
            }
            if Self.checkCredits(credits, of: drawn) == false {
                PBTTrace.firstFailure(drawn, latch: latch)
            }
        }
        tally.report()
        tally.requireFired(CreditAddGen.labels, unlessFailed: latch, sourceLocation: #_sourceLocation)
    }
}

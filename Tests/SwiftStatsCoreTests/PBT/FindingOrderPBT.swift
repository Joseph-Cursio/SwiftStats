import PropertyBased
@testable import SwiftStatsCore
import Testing

/// The order a scan report lists its findings in (PRD §7.16,
/// `PackageScanner.findingOrder`'s doc comment, decided 2026-12-02, every
/// string by its UTF-8 bytes since 2026-12-03): a
/// list of findings with deliberate ties (`FindingOrderGen`) sorts to one
/// list whatever order it comes in, and the order is a strict weak order
/// that is total on distinct findings, in the order its doc comment
/// lists. `ScannerRobustnessTests` holds the report-level examples; the
/// property here has its own, calling its shared check, and a meta-test
/// that feeds a planted defect's ordering to that check.
@Suite("Finding order: properties", .tags(.pbt))
struct FindingOrderPBT {
    /// The law's base runs, over the engine's 100: a list of at most
    /// eight findings costs microseconds, and a swap of two parts in the
    /// order fails the law only on a pair differing in both, the other way
    /// round. Measured over 100,000 draws, kind compared before severity
    /// fails in 1.39 percent, the rarest planted defect (the locations'
    /// spelling left out in 3.6, the order before 2026-12-03 in 12.9), so
    /// `(1 - 0.0139)^1000`, about 8 * 10^-7, is the most a single run
    /// misses one (design D14's 10^-6). A string read as a `String` fails
    /// in 1.76 percent for the first location's file, 2.6 for the owner,
    /// 3.3 for a later file, 4.5 for the symbol, 4.7 for the category and
    /// 5.1 for the message; the tool, rule and severity pools are ASCII,
    /// where `String` and bytes agree, so `ScannerRobustnessTests` spells
    /// each three ways. The rarest required antecedent, a pair alike but
    /// for the spelling of the first location's owner, comes in 1.54
    /// percent of lists (18 of `FindingOrderGenTests`' 1,000); such a pair
    /// in a later location (1.36), a pair first told apart by a file or an
    /// owner `String` orders neither way (1.21, 0.79) and a pair alike but
    /// for the spelling of the first file (0.80) are too rare to require,
    /// and the examples here and in `ScannerRobustnessTests` hold each.
    static let orderRuns = 1_000
    /// The antecedents the law must reach at least once each.
    static let orderAntecedents = [
        FindingOrderGen.equalPair, FindingOrderGen.tiedPair, FindingOrderGen.swappedTie, FindingOrderGen.tiedChain,
        FindingOrderGen.missingOnly, FindingOrderGen.prefixOnly,
        FindingOrderGen.adjacentPair
    ] + [FindingOrderGen.Step.message, .category, .symbol, .owner].map { part in
        FindingOrderGen.spelledOnlyIn(FindingOrderGen.partName(part))
    } + [FindingOrderGen.Step.message, .category, .symbol].map { part in
        FindingOrderGen.unorderedFirstIn(FindingOrderGen.partName(part))
    } + FindingOrderGen.comparedParts.map { FindingOrderGen.onlyIn(FindingOrderGen.partName($0)) }

    /// "cafe" with an e and a combining acute (U+0301): `==` reads it as
    /// equal to `precomposed`, and its bytes come first (0x65 before 0xC3).
    static let decomposed = "cafe\u{301}"
    /// "cafe" with a precomposed é (U+00E9).
    static let precomposed = "caf\u{E9}"
    /// "cafés" with a precomposed é: on this runtime `String` compares it
    /// and `decomposed` neither less, greater nor equal; its bytes come
    /// after both spellings of "cafe".
    static let longer = "caf\u{E9}s"

    /// Whether `lhs` comes before `rhs` in the order `findingOrder`'s doc
    /// comment lists, written part by part from it, not as the code's
    /// tuples: the first place (an empty file, line 0 and column 0 for a
    /// missing one), tool, rule, message, severity, kind by raw value,
    /// category and symbol (a missing one first), then the locations in
    /// turn (`locationListedBefore(_:_:)`), a list beginning another
    /// first; every string by its UTF-8 bytes (`bytesBefore(_:_:)`), never
    /// as a `String`.
    static func listedBefore(_ lhs: Finding, _ rhs: Finding) -> Bool {
        let left = lhs.locations.first
        let right = rhs.locations.first
        if sameBytes(left?.file ?? "", right?.file ?? "") == false {
            return bytesBefore(left?.file ?? "", right?.file ?? "")
        }
        for (one, other) in [(left?.line ?? 0, right?.line ?? 0), (left?.column ?? 0, right?.column ?? 0)]
        where one != other {
            return one < other
        }
        let names = [
            (lhs.tool, rhs.tool), (lhs.rule, rhs.rule), (lhs.message, rhs.message), (lhs.severity, rhs.severity),
            (lhs.kind.rawValue, rhs.kind.rawValue)
        ]
        for (one, other) in names where sameBytes(one, other) == false {
            return bytesBefore(one, other)
        }
        for (one, other) in [(lhs.category, rhs.category), (lhs.symbol, rhs.symbol)]
        where FindingOrderGen.sameBytes(one, other) == false {
            return missingBefore(one, other, by: bytesBefore)
        }
        for (one, other) in zip(lhs.locations, rhs.locations)
        where locationListedBefore(one, other) || locationListedBefore(other, one) {
            return locationListedBefore(one, other)
        }
        return lhs.locations.count < rhs.locations.count
    }

    /// Whether location `lhs` comes before `rhs` as the doc comment lists:
    /// file, line and column (a missing one first), what it attaches to by
    /// raw value, then owner (a missing one first), each string by its
    /// UTF-8 bytes.
    static func locationListedBefore(_ lhs: FindingLocation, _ rhs: FindingLocation) -> Bool {
        if sameBytes(lhs.file, rhs.file) == false {
            return bytesBefore(lhs.file, rhs.file)
        }
        for (one, other) in [(lhs.line, rhs.line), (lhs.column, rhs.column)] where one != other {
            return missingBefore(one, other, by: <)
        }
        if lhs.attachedTo != rhs.attachedTo {
            return bytesBefore(lhs.attachedTo.rawValue, rhs.attachedTo.rawValue)
        }
        return missingBefore(lhs.owner, rhs.owner, by: bytesBefore)
    }

    /// Whether `one`'s UTF-8 bytes come before `other`'s, a prefix first.
    static func bytesBefore(_ one: String, _ other: String) -> Bool {
        one.utf8.lexicographicallyPrecedes(other.utf8)
    }

    /// Whether `one` and `other` have the same UTF-8 bytes.
    static func sameBytes(_ one: String, _ other: String) -> Bool {
        one.utf8.elementsEqual(other.utf8)
    }

    /// Whether `one` comes before `other`, a missing value first and two
    /// values by `before`.
    static func missingBefore<Value>(_ one: Value?, _ other: Value?, by before: (Value, Value) -> Bool) -> Bool {
        guard let other else {
            return false
        }
        guard let one else {
            return true
        }
        return before(one, other)
    }

    /// Whether the order's results on `findings` keep the law: `sorted`
    /// (the findings sorted as built) and `resorted` (sorted from another
    /// order of them) are one list; and `before`, where `before[i][j]` is
    /// what the order said of findings `i` and `j`, puts no finding before
    /// itself, holds exactly one of before, equal and after for each pair
    /// (equal meaning the same byte for byte, `FindingOrderGen.sameSpelling`),
    /// is transitive, and agrees with `listedBefore(_:_:)`. Records an
    /// issue for each law that fails, naming its first failing case and
    /// how many fail, building the text only then.
    static func checkOrder(_ findings: [Finding], before: [[Bool]], sorted: [Finding], resorted: [Finding]) -> Bool {
        var failures: [String: (first: String, count: Int)] = [:]
        let fail = { (law: String, failing: String) in
            failures[law, default: (failing, 0)].count += 1
        }
        if sorted.elementsEqual(resorted, by: FindingOrderGen.sameSpelling) == false {
            fail("sorts the same findings to one list from two orders", "the drawn and the shuffled")
        }
        // Each finding's strings as bytes, once, for "the same byte for byte".
        let spelled = findings.map { FindingOrderGen.spellings($0).map { Array($0.utf8) } }
        for first in findings.indices {
            if before[first][first] {
                fail("puts no finding before itself", "finding \(first)")
            }
            for second in findings.indices where first != second {
                let listed = listedBefore(findings[first], findings[second])
                if before[first][second] != listed {
                    let said = before[first][second]
                    fail("orders each pair as listed", "\(first) before \(second) \(said), listed \(listed)")
                }
                let same = findings[first] == findings[second] && spelled[first] == spelled[second]
                let held = [before[first][second], same, before[second][first]]
                if first < second, held.filter(\.self).count != 1 {
                    fail("holds exactly one of before, equal and after", "\(first) and \(second) hold \(held)")
                }
                for third in findings.indices where before[first][second] && before[second][third] {
                    if before[first][third] == false {
                        fail("is transitive", "\(first) before \(second) before \(third), not \(first) before \(third)")
                    }
                }
            }
        }
        for (law, failure) in failures.sorted(by: { $0.key < $1.key }) {
            Issue.record(Comment(rawValue: PBTTrace.ascii(
                "ordering findings fails: it \(law) (\(failure.count) failing, the first \(failure.first))"
            )))
        }
        return failures.isEmpty
    }

    /// What `isBefore` says of each pair of `findings`.
    static func ordering(_ findings: [Finding], by isBefore: (Finding, Finding) -> Bool) -> [[Bool]] {
        findings.map { lhs in findings.map { rhs in isBefore(lhs, rhs) } }
    }

    /// A finding of `swiftlint` and rule `unused`, with message `m` and at
    /// line 3, column 5 of `Sources/A.swift` unless `message` and
    /// `locations` say otherwise, alike but for the fields given.
    private static func tied(
        message: String = "m",
        severity: String = "warning",
        kind: FindingKind = .defect,
        category: String? = nil,
        symbol: String? = nil,
        locations: [FindingLocation] = [place()]
    ) -> Finding {
        Finding(
            tool: "swiftlint",
            rule: "unused",
            category: category,
            kind: kind,
            severity: severity,
            message: message,
            symbol: symbol,
            locations: locations
        )
    }

    /// A location in `file`, at `line` and `column`, attached to `target`
    /// with `owner`; by default line 3, column 5 of `Sources/A.swift`,
    /// attached to its file.
    private static func place(
        _ file: String = "Sources/A.swift",
        line: Int? = 3,
        column: Int? = 5,
        target: FindingTarget = .file,
        owner: String? = nil
    ) -> FindingLocation {
        FindingLocation(file: file, line: line, column: column, attachedTo: target, owner: owner)
    }

    /// Findings alike in first place, tool, rule and message, or in all
    /// but the message (three spellings, two of which `String` orders
    /// neither way, by their bytes), each after the one before it by one
    /// field, a missing one before a present one.
    static func tiedByFields() -> [Finding] {
        [
            tied(message: decomposed, severity: "error"),
            tied(message: precomposed, severity: "error"),
            tied(message: longer, severity: "error"),
            tied(severity: "error"),
            tied(kind: .census, category: "z", symbol: "z"),
            tied(),
            tied(category: "a"),
            tied(category: "a", symbol: "s")
        ]
    }

    /// Findings alike in first place, tool, rule and message, each after
    /// the one before it by a location's other fields, the bytes of its
    /// owner, or a later location; the first and fourth owners and the
    /// last two later files are texts `String` orders neither way.
    static func tiedByLocations() -> [Finding] {
        let owned = place(target: .function, owner: "Lib::g()")
        return [
            tied(),
            tied(locations: [place(target: .function, owner: "Lib::\(decomposed)")]),
            tied(locations: [place(target: .function, owner: "Lib::\(decomposed)()")]),
            tied(locations: [place(target: .function, owner: "Lib::\(precomposed)()")]),
            tied(locations: [place(target: .function, owner: "Lib::\(longer)")]),
            tied(locations: [place(target: .function, owner: "Lib::f()")]),
            tied(locations: [owned]),
            tied(locations: [owned, place("Sources/B.swift", line: nil, column: nil)]),
            tied(locations: [owned, place("Sources/B.swift", line: 1, column: nil)]),
            tied(locations: [owned, place("Sources/B.swift", line: 1, column: 2)]),
            tied(locations: [owned, place("Sources/\(decomposed)")]),
            tied(locations: [owned, place("Sources/\(longer)")])
        ]
    }

    /// Findings alike in first place, tool, rule and message, missing a
    /// location, or a line or column at the first, or with one more
    /// location, each after the one before it.
    static func missingPlaces() -> [Finding] {
        [
            tied(locations: []),
            tied(locations: [place("", line: nil, column: nil)]),
            tied(locations: [place("", line: 0, column: nil)]),
            tied(locations: [place("", line: 0, column: 0)]),
            tied(locations: [place("", line: 0, column: 0), place("")])
        ]
    }

    /// The tie examples' findings, and one with no location, for the
    /// planted defects.
    static func plantedInput() -> [Finding] {
        tiedByFields() + tiedByLocations().dropFirst() + [tied(locations: [])]
    }

    // MARK: The law

    /// Invariant: findings sort to one list whatever order they come in,
    /// in a strict weak order total on distinct findings: none before
    /// itself, of two exactly one first or the two equal, before
    /// transitive; and it is the order `findingOrder`'s doc lists.
    /// Why it holds: PRD §7.16's order and `findingOrder`'s doc comment
    /// (decided 2026-12-02): after the first place, tool, rule and
    /// message come severity, kind, category, symbol and every location,
    /// which with them are every field `Finding` has, each compared by a
    /// total order: numbers as numbers and every string by its UTF-8 bytes
    /// (decided 2026-12-03), so only the same finding, byte for byte,
    /// ties.
    /// Why it might not: a field left out, two swapped, or a missing value
    /// put last still orders most findings; only findings alike up to that
    /// field tell, so each listed finding is a step from an earlier one.
    /// And a string compared as a `String` breaks the order two ways:
    /// `==` reads two spellings of one text (an é precomposed or
    /// decomposed) as equal, so findings alike but for that would tie and
    /// keep their input order; and on this runtime `<` reads "cafe" with a
    /// combining acute and "cafés" precomposed as neither less, greater
    /// nor equal, so neither finding would come first. The file, message,
    /// category, symbol and owner pools each hold a pair of each kind, and
    /// one step changes only a later location's file.
    /// Oracle: the laws of a strict weak order, a shuffle (metamorphic),
    /// and the listed order written part by part (`listedBefore(_:_:)`);
    /// planted defects: the order before 2026-12-02, the order before
    /// 2026-12-03 (as its code read: `String`s, then bytes where `==` holds), `<`
    /// as `<=`, the order reversed, kind compared before severity, a
    /// missing category last, the later locations left out, the first
    /// location's other fields unread, a location's owner left out, the
    /// strings' spelling left out, and the locations' spelling left out
    /// (`orderDefectsDetected`). Planted in `findingOrder` itself in a
    /// scratch clone, the order before 2026-12-02, kind before severity,
    /// a missing category last, category and symbol swapped, the later
    /// locations left out, the first location's other fields unread, the
    /// owner left out, a missing line last, the strings' bytes unread and
    /// the locations' bytes unread were each detected in 20 of 20 runs; a
    /// shrunk failure of the first is two findings whose only
    /// difference is a missing column against column 0. Planted on
    /// 2026-12-03, the order before 2026-12-03, the owner left out, and
    /// the message, category, symbol, first location's file or a later
    /// location's file compared as `String`s were each detected in 20 of
    /// 20 runs; a shrunk failure of the first is two findings with no
    /// location whose only difference is a message "cafés" against "cafe"
    /// with a combining acute. The tool, rule or severity compared as
    /// `String`s passes here (ASCII pools) and fails an example.
    /// Tier: Strict (stop-ship).
    @Test(
        "findings sort to one list whatever order they come in, in a strict weak order total on distinct findings",
        .timeLimit(PBTBudget.timeLimit)
    )
    func findingsTotallyOrdered() async {
        let latch = FirstFailureLatch()
        let tally = AntecedentTally()
        await propertyCheck(count: PBTBudget.runs(Self.orderRuns), input: FindingOrderGen.drawn) { drawn in
            PBTTrace.note(drawn)
            for label in FindingOrderGen.orderLabels(of: drawn) {
                tally.fire(label)
            }
            let findings = drawn.findings
            let passed = Self.checkOrder(
                findings,
                before: findings.map { lhs in findings.map { rhs in PackageScanner.findingOrder(lhs, rhs) } },
                sorted: findings.sorted(by: PackageScanner.findingOrder),
                resorted: drawn.shuffled.sorted(by: PackageScanner.findingOrder)
            )
            if passed == false {
                PBTTrace.firstFailure(drawn, latch: latch)
            }
        }
        tally.report()
        tally.requireFired(Self.orderAntecedents, unlessFailed: latch, sourceLocation: #_sourceLocation)
    }

    @Test("findings alike in first place, tool, rule and message keep the law, sorted from either end")
    func tiedByFieldsOrdered() {
        let findings = Self.tiedByFields()

        #expect(Self.checkOrder(
            findings,
            before: Self.ordering(findings, by: PackageScanner.findingOrder),
            sorted: findings.sorted(by: PackageScanner.findingOrder),
            resorted: findings.reversed().sorted(by: PackageScanner.findingOrder)
        ))
        let fromReversed = findings.reversed().sorted(by: PackageScanner.findingOrder)
        #expect(fromReversed.elementsEqual(findings, by: FindingOrderGen.sameSpelling))
    }

    @Test("findings alike but for a location keep the law, sorted from either end")
    func tiedByLocationsOrdered() {
        let findings = Self.tiedByLocations()

        #expect(Self.checkOrder(
            findings,
            before: Self.ordering(findings, by: PackageScanner.findingOrder),
            sorted: findings.sorted(by: PackageScanner.findingOrder),
            resorted: findings.reversed().sorted(by: PackageScanner.findingOrder)
        ))
        let fromReversed = findings.reversed().sorted(by: PackageScanner.findingOrder)
        #expect(fromReversed.elementsEqual(findings, by: FindingOrderGen.sameSpelling))
    }

    @Test("findings with no location, or no line or column at the first, keep the law, sorted from either end")
    func missingPlacesOrdered() {
        let findings = Self.missingPlaces()

        #expect(Self.checkOrder(
            findings,
            before: Self.ordering(findings, by: PackageScanner.findingOrder),
            sorted: findings.sorted(by: PackageScanner.findingOrder),
            resorted: findings.reversed().sorted(by: PackageScanner.findingOrder)
        ))
        let fromReversed = findings.reversed().sorted(by: PackageScanner.findingOrder)
        #expect(fromReversed.elementsEqual(findings, by: FindingOrderGen.sameSpelling))
    }
}

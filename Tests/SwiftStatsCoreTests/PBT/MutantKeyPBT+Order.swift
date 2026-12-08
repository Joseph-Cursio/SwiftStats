//
//  MutantKeyPBT+Order.swift
//  SwiftStatsCoreTests
//
//  P3.2: `MutantKey`'s `<` is a strict total order, consistent with `==`,
//  and it is the order its doc comment lists, by path, line, column,
//  operator and occurrence; over triples of keys each a step from the one
//  before (`MutantKeyGen+Order`), with its examples (keys one part apart,
//  keys at the edges, SwiftMutator's recorded keys) and the meta-test
//  feeding planted defects' orderings to its check. Paths and operators
//  compare in NFC, by their bytes (decided 2026-12-04), and either may
//  begin another respelled, where Swift's `String <` isn't a strict weak
//  order.
//

import Foundation
import PropertyBased
@testable import SwiftStatsCore
import Testing

/// P3.2, its examples and its planted defects.
extension MutantKeyPBT {
    /// P3.2's base runs, over the engine's 100: a triple costs
    /// microseconds, and a swap of two parts in the tuple fails the law
    /// only on a pair differing in both, the other way round. Measured over
    /// 200,000 draws, line and column swapped fails in 1.22 percent, the
    /// rarest (operator and occurrence in 1.8; column and operator, path
    /// and line in 2.5; paths compared as `String`s in 4.1, operators in
    /// 4.5; paths compared by scalars in 11.5; the occurrence left out in
    /// 15.9), so `(1 - 0.0122)^1500`, about 10^-8, is the most a single run
    /// misses one (design D14's 10^-6). It was 1,000 runs until
    /// `Step.extended` (decided 2026-12-04) thinned the other steps. The
    /// rarest antecedent, keys differing only in operators, one respelled
    /// beginning the other, comes in 67 of `MutantKeyGenTests`' 1,000
    /// triples.
    static let orderRuns = 1_500
    /// The antecedents P3.2 must reach at least once each.
    static let orderAntecedents = [
        MutantKeyGen.equalPair, MutantKeyGen.respelledPair, MutantKeyGen.respelledPrefix,
        MutantKeyGen.respelledOperatorPrefix, MutantKeyGen.threeDifferent, MutantKeyGen.twoParts
    ] + [MutantKeyGen.Step.path, .line, .column, .operatorID, .occurrence].map(MutantKeyGen.onlyIn)

    /// Whether `lhs` comes before `rhs` in the order `<`'s doc comment
    /// lists: the first part in which they differ, by path, line, column,
    /// operator and occurrence, is smaller in `lhs`; paths and operators
    /// differ as `String`s do, by canonical equivalence, and compare by
    /// the UTF-8 bytes of their NFC. Written part by part, not as the
    /// code's tuple, and normalised here, not with `NFCPath`.
    static func listedBefore(_ lhs: MutantKey, _ rhs: MutantKey) -> Bool {
        if lhs.path != rhs.path {
            return nfcPrecedes(lhs.path, rhs.path)
        }
        if lhs.line != rhs.line {
            return lhs.line < rhs.line
        }
        if lhs.column != rhs.column {
            return lhs.column < rhs.column
        }
        if lhs.operatorID != rhs.operatorID {
            return nfcPrecedes(lhs.operatorID, rhs.operatorID)
        }
        return lhs.occurrence < rhs.occurrence
    }

    /// Whether `lhs`'s NFC comes before `rhs`'s, by UTF-8 bytes.
    static func nfcPrecedes(_ lhs: String, _ rhs: String) -> Bool {
        Array(lhs.precomposedStringWithCanonicalMapping.utf8)
            .lexicographicallyPrecedes(Array(rhs.precomposedStringWithCanonicalMapping.utf8))
    }

    /// Whether `before`, where `before[i][j]` is what `<` said of
    /// `keys[i]` and `keys[j]`, is a strict total order consistent with
    /// `==` and the listed order: no key before itself; of each pair,
    /// exactly one before the other or the two equal; before transitive;
    /// and each pair ordered as `listedBefore(_:_:)` says. Records an issue
    /// for each law that fails.
    static func checkOrder(_ keys: [MutantKey], before: [[Bool]]) -> Bool {
        var laws: [(holds: Bool, law: String)] = []
        for index in keys.indices {
            laws.append((before[index][index] == false, "never puts key \(index + 1) before itself"))
        }
        for first in keys.indices {
            for second in keys.indices where first != second {
                let listed = listedBefore(keys[first], keys[second])
                laws.append((
                    before[first][second] == listed,
                    "puts key \(first + 1) before key \(second + 1) exactly when the order listed does (it "
                        + (listed ? "does" : "doesn't") + ")"
                ))
                guard first < second else {
                    continue
                }
                let held = [before[first][second], keys[first] == keys[second], before[second][first]]
                laws.append((
                    held.filter(\.self).count == 1,
                    "holds exactly one of key \(first + 1) before key \(second + 1), the two equal, and the other "
                        + "way round (holds \(held))"
                ))
            }
        }
        for first in keys.indices {
            for second in keys.indices where second != first {
                for third in keys.indices where third != first && third != second {
                    let chained = before[first][second] && before[second][third]
                    laws.append((
                        chained == false || before[first][third],
                        "puts key \(first + 1) before key \(third + 1), as it puts key \(first + 1) before key "
                            + "\(second + 1) and key \(second + 1) before key \(third + 1)"
                    ))
                }
            }
        }
        return holds(laws, subject: "ordering " + MutantKeyGen.Triple(keys: keys).testDescription)
    }

    /// What `isBefore` says of each pair of `keys`, the planted defects'
    /// orderings.
    static func ordering(_ keys: [MutantKey], by isBefore: (MutantKey, MutantKey) -> Bool) -> [[Bool]] {
        keys.map { lhs in keys.map { rhs in isBefore(lhs, rhs) } }
    }

    /// A key whose path holds a composed `é`: line 12, column 9,
    /// `SwapTernary`, occurrence 0.
    static func cafe() -> MutantKey {
        key("Sources/Caf\u{E9}.swift", "SwapTernary", occurrence: 0)
    }

    /// `key` after `steps`, each part taken from `source`.
    static func stepped(_ key: MutantKey, from source: MutantKey, _ steps: MutantKeyGen.Step...) -> MutantKey {
        steps.reduce(key) { MutantKeyGen.stepped($0, by: $1, from: source) }
    }

    // MARK: P3.2

    /// Invariant: `<` on mutant keys is a strict total order consistent
    /// with `==`: no key comes before itself; of two keys, exactly one
    /// comes before the other or the two are equal; and coming before is
    /// transitive. It is the order `<`'s doc comment lists: by path, line,
    /// column, operator and occurrence, the first part that differs
    /// deciding.
    /// Why it holds: `<`'s doc comment, and its tuple comparison of the
    /// five parts in that order, paths and operators as `NFCPath`s (NFC,
    /// then bytes, decided 2026-12-04), each part's own `<` a strict total
    /// order consistent with `==`, as `MutantKey`'s synthesized `==`
    /// compares the same five parts and `String`'s `==` is canonical
    /// equivalence, which NFC preserves. `String <` itself isn't a strict
    /// weak order where one text begins another spelled otherwise, so the
    /// generator draws such paths and operators (`MutantKeyGen.Step`'s
    /// `extended` and `extendedOperator`).
    /// Why it might not: a part left out of the tuple, or two parts
    /// swapped, still orders most keys; only keys that tie on the parts
    /// before it tell, so each key of a triple is a step from the one
    /// before. A path compared by its scalars or raw bytes would order two
    /// spellings of one path, which `==` reads as equal; a path or operator
    /// compared as a `String` would leave a respelled one beginning another
    /// unordered. Every antecedent must fire (the tally): equal keys, equal
    /// keys whose paths differ in scalars, keys whose paths differ, one
    /// respelled beginning the other, keys differing only in operators, one
    /// respelled beginning the other, keys differing only in each part,
    /// keys differing in two parts, and three different keys.
    /// Oracle: the laws of a strict total order, plus the listed order
    /// written part by part (`listedBefore(_:_:)`); planted defects: `<`
    /// as `<=`, as `!=`, replaced with false, reversed, the occurrence left
    /// out, line and column swapped, paths compared by scalars, and paths
    /// or operators compared as `String`s (the order before 2026-12-04).
    /// Planted
    /// in `<` itself, `<=` was detected in 1 of 1 runs (every input), and
    /// `!=`, false, the occurrence left out, and operator and occurrence,
    /// line and column, or path and line swapped each in 20 of 20. After
    /// the 2026-12-04 decision, the `String` tuple put back, operators
    /// alone compared as `String`s, and operator and occurrence swapped
    /// were each detected in 20 of 20 at 1,500 runs.
    /// Tier: Strict (stop-ship).
    @Test(
        "mutant keys' order is a strict total order consistent with ==, by path, line, column, operator and occurrence",
        .timeLimit(PBTBudget.timeLimit)
    )
    func keysStrictlyOrdered() async {
        let latch = FirstFailureLatch()
        let tally = AntecedentTally()
        await propertyCheck(count: PBTBudget.runs(Self.orderRuns), input: MutantKeyGen.triple) { triple in
            PBTTrace.note(triple)
            for label in MutantKeyGen.orderLabels(of: triple.keys) {
                tally.fire(label)
            }
            let before = triple.keys.map { lhs in triple.keys.map { rhs in lhs < rhs } }
            if Self.checkOrder(triple.keys, before: before) == false {
                PBTTrace.firstFailure(triple, latch: latch)
            }
        }
        tally.report()
        tally.requireFired(Self.orderAntecedents, unlessFailed: latch, sourceLocation: #_sourceLocation)
    }

    @Test("keys one part apart, and two spellings of one path, are ordered by the first part that differs")
    func onePartApartOrdered() {
        let cafe = Self.cafe()
        // Every part differs from cafe's; the line is smaller, the column larger.
        let source = MutantKey(path: "p", operatorID: "NegateConditional", line: 4, column: 30, occurrence: 1)
        let respelled = Self.stepped(cafe, from: source, .respelled)
        let repeated = Self.stepped(cafe, from: source, .respelled, .occurrence)
        let columns = Self.stepped(cafe, from: source, .column)
        let operators = Self.stepped(cafe, from: source, .operatorID)

        for keys in [[cafe, respelled, repeated], [repeated, columns, operators], [operators, cafe, columns]] {
            let before = keys.map { lhs in keys.map { rhs in lhs < rhs } }

            #expect(Self.checkOrder(keys, before: before))
        }
        #expect(cafe == respelled && (cafe < respelled) == false && (respelled < cafe) == false)
        #expect(cafe < repeated && cafe < columns && operators < cafe)
    }

    @Test("keys at the edges are ordered: the largest numbers, and a path that begins another")
    func edgeKeysOrdered() {
        let largest = MutantKey(path: "a", operatorID: "Op", line: Int.max, column: Int.max, occurrence: Int.max - 1)
        let shorter = MutantKey(path: "a", operatorID: "Op", line: 1, column: 1, occurrence: 0)
        let longer = MutantKey(path: "a/b", operatorID: "Op", line: 1, column: 1, occurrence: 0)
        let keys = [largest, shorter, longer]
        let before = keys.map { lhs in keys.map { rhs in lhs < rhs } }

        #expect(Self.checkOrder(keys, before: before))
        #expect(shorter < largest && largest < longer)
    }

    @Test("SwiftMutator's recorded keys, three at a time in recorded order, are ordered as listed")
    func recordedKeysOrdered() throws {
        let keys = try Self.recordedSpellings().compactMap(MutantKey.init(spelled:))

        #expect(keys.count == 140)
        for start in 0..<(keys.count - 2) {
            let triple = Array(keys[start..<(start + 3)])
            let before = triple.map { lhs in triple.map { rhs in lhs < rhs } }

            #expect(Self.checkOrder(triple, before: before))
        }
    }

    @Test("a planted defect's ordering fails P3.2's laws")
    func orderDefectsDetected() {
        let cafe = Self.cafe()
        // Every part differs from cafe's; the line is smaller, the column larger.
        let source = MutantKey(path: "p", operatorID: "NegateConditional", line: 4, column: 30, occurrence: 1)
        let repeated = Self.stepped(cafe, from: source, .occurrence)
        let three = [cafe, repeated, Self.stepped(cafe, from: source, .line, .column)]
        let spellings = [cafe, Self.stepped(cafe, from: source, .respelled), repeated]

        PlantedDefect.expectDetected("< read as <=", sourceLocation: #_sourceLocation) {
            Self.checkOrder(three, before: Self.ordering(three) { ($1 < $0) == false })
        }
        PlantedDefect.expectDetected("< read as !=", sourceLocation: #_sourceLocation) {
            Self.checkOrder(three, before: Self.ordering(three) { $0 != $1 })
        }
        PlantedDefect.expectDetected("the comparison replaced with false", sourceLocation: #_sourceLocation) {
            Self.checkOrder(three, before: Self.ordering(three) { _, _ in false })
        }
        PlantedDefect.expectDetected("the order reversed", sourceLocation: #_sourceLocation) {
            Self.checkOrder(three, before: Self.ordering(three) { $1 < $0 })
        }
        PlantedDefect.expectDetected("the occurrence left out", sourceLocation: #_sourceLocation) {
            Self.checkOrder(three, before: Self.ordering(three) { lhs, rhs in
                (lhs.path, lhs.line, lhs.column, lhs.operatorID) < (rhs.path, rhs.line, rhs.column, rhs.operatorID)
            })
        }
        PlantedDefect.expectDetected("line and column swapped", sourceLocation: #_sourceLocation) {
            Self.checkOrder(three, before: Self.ordering(three) { lhs, rhs in
                (lhs.path, lhs.column, lhs.line, lhs.operatorID, lhs.occurrence)
                    < (rhs.path, rhs.column, rhs.line, rhs.operatorID, rhs.occurrence)
            })
        }
        PlantedDefect.expectDetected("paths compared by scalars", sourceLocation: #_sourceLocation) {
            Self.checkOrder(spellings, before: Self.ordering(spellings) { lhs, rhs in
                lhs.path.unicodeScalars.lexicographicallyPrecedes(rhs.path.unicodeScalars)
            })
        }
    }

    @Test("a planted order comparing paths or operators as Strings, the order before 2026-12-04, fails P3.2's laws")
    func stringOrderDefectsDetected() {
        // A path ending right after a decomposed é, the same composed, and
        // the composed one lengthened.
        let short = MutantKey(path: "Sources/Cafe\u{301}", operatorID: "Op", line: 1, column: 1, occurrence: 0)
        let source = MutantKey(path: "p", operatorID: "NegateConditional", line: 4, column: 30, occurrence: 1)
        let prefixed = [short] + [MutantKeyGen.Step.respelled, .extended].map { step in
            Self.stepped(short, from: source, step)
        }
        // The same with an operator ending right after a decomposed é.
        let swap = MutantKey(path: "a.swift", operatorID: "Swape\u{301}", line: 1, column: 1, occurrence: 0)
        let swapped = MutantKey(path: "b", operatorID: "Swap\u{E9}", line: 2, column: 2, occurrence: 1)
        let operators = [swap] + [MutantKeyGen.Step.operatorID, .extendedOperator].map { step in
            Self.stepped(swap, from: swapped, step)
        }

        PlantedDefect.expectDetected("paths compared as Strings", sourceLocation: #_sourceLocation) {
            Self.checkOrder(prefixed, before: Self.ordering(prefixed) { lhs, rhs in
                (lhs.path, lhs.line, lhs.column, lhs.operatorID, lhs.occurrence)
                    < (rhs.path, rhs.line, rhs.column, rhs.operatorID, rhs.occurrence)
            })
        }
        PlantedDefect.expectDetected("operators compared as Strings", sourceLocation: #_sourceLocation) {
            Self.checkOrder(operators, before: Self.ordering(operators) { lhs, rhs in
                (NFCPath(lhs.path), lhs.line, lhs.column, lhs.operatorID, lhs.occurrence)
                    < (NFCPath(rhs.path), rhs.line, rhs.column, rhs.operatorID, rhs.occurrence)
            })
        }
    }
}

import Foundation
@testable import SwiftStatsCore
import Testing

/// A results file holding a key whose `occurrence` is below 0 (M6, design
/// §2; decided 2026-12-01), from hand-written lines: SwiftMutator writes 0
/// or more, so a line that reads holding one, a `mutant` line, a `retired`
/// line's keys or a header's not-covered entries, refuses the file as
/// malformed; a line that doesn't read is skipped and counted whatever
/// occurrence it holds.
@Suite("Negative occurrences in a results file")
struct MutationOccurrenceTests {
    /// The library file the hand-written runs mutate.
    private static let path = "Sources/Lib/Lib.swift"
    /// Its hash in the tree.
    private static let firstHash = String(repeating: "a", count: 64)
    /// A key of the library file with occurrence -1.
    private static let negative = MutantKey(path: path, operatorID: "SwapTernary", line: 2, column: 9, occurrence: -1)
    /// Why a file holding `negative` is refused.
    private static let reason = "the results file has occurrence -1; SwiftMutator writes 0 or more"

    /// A key on `line` of the library file, occurrence 0.
    private static func key(line: Int) -> MutantKey {
        MutantKey(path: path, operatorID: "RelationalBoundary", line: line, column: 9, occurrence: 0)
    }

    /// Why reading `lines` failed, or nil when it didn't.
    private static func failure(_ lines: [String]) -> String? {
        do {
            _ = try MutationResultsFile.read(ResultsLines.file(lines))
            return nil
        } catch {
            return error.description
        }
    }

    @Test("a mutant line that reads with an occurrence below 0 refuses the file, naming the occurrence, Int.min too")
    func negativeMutantRefuses() {
        let header = ResultsLines.header(.init(discovered: 1))

        #expect(Self.failure([header, ResultsLines.mutant(.init(occurrence: -1))]) == Self.reason)
        #expect(Self.failure([header, ResultsLines.mutant(.init(occurrence: Int.min))])
            == "the results file has occurrence -9223372036854775808; SwiftMutator writes 0 or more")
        #expect(Self.failure([header, ResultsLines.mutant(.init(occurrence: 0))]) == nil)
    }

    @Test("""
        a retired line, or a header's not-covered entries, in a whole tree's header or a delta's, that read with \
        a key whose occurrence is below 0 refuse the file
        """)
    func negativeRetiredOrNotCoveredRefuses() {
        let tree = [Self.path: Self.firstHash]
        let header = ResultsLines.header(.init(discovered: 1, tree: tree))
        let retired = ResultsLines.retired(session: 1, keys: [Self.key(line: 3), Self.negative])
        let delta = ResultsLines.header(.init(
            session: 2,
            discovered: 1,
            delta: .init(base: tree, files: [:]),
            notCovered: [Self.key(line: 4), Self.negative]
        ))

        #expect(Self.failure([header, ResultsLines.mutant(.init()), retired]) == Self.reason)
        #expect(Self.failure([ResultsLines.header(.init(discovered: 1, notCovered: [Self.negative]))]) == Self.reason)
        #expect(Self.failure([header, delta]) == Self.reason)
    }

    @Test("an occurrence below 0 in a line that doesn't read refuses nothing: the line is skipped and counted")
    func negativeInSkippedLineReads() throws {
        let lines = [
            ResultsLines.header(.init(discovered: 1)),
            ResultsLines.mutant(.init(occurrence: -1, session: 2)),
            ResultsLines.mutant(.init(occurrence: -1, outcome: "vanished")),
            ResultsLines.retired(session: 2, keys: [Self.negative]),
            ResultsLines.header(.init(
                session: 2,
                discovered: 1,
                delta: .init(base: ["Elsewhere.swift": Self.firstHash], files: [:]),
                notCovered: [Self.negative]
            )),
            String(ResultsLines.mutant(.init(occurrence: -1)).prefix(40)),
            ResultsLines.mutant(.init())
        ]

        guard case .results(let results) = try MutationResultsFile.read(ResultsLines.file(lines)) else {
            Issue.record("the lines hold no results")
            return
        }

        #expect(results.skippedLines == [2, 3, 4, 5, 6])
        #expect(results.mutants.map(\.key) == [Self.key(line: 3)])
    }
}

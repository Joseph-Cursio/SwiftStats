import PropertyBased
@testable import SwiftStatsCore
import Testing

/// What M1's chains draw (test design §5.2, step 25c, D14): each later
/// run's tree commands changing the previous run's new tree as their
/// preconditions say, its base the previous run's merged report at the
/// commit that run tested, its run testing its own commit and naming its
/// own suspect test, and, from a fixed seed, how often a chain holds each
/// command and falls in each class the property tallies. The counts hold
/// under this engine's generator code and this standard library; a change
/// to either, to `ChainGen`'s ranges or `MergeSlot`'s commands, or to what
/// the merge makes of a chain's runs, redraws them.
@Suite("Mutation merge chain draws")
struct MergeChainGenTests {
    /// A run of a chain applied, and the report its merge left.
    struct Walked {
        /// The run applied.
        let run: MergeBase.Run
        /// Its merge's report.
        let report: MutationReport
    }

    /// The chains the meta-test draws: design D14's thousand.
    static let draws = 1_000
    /// How often each command occurs in the thousand chains.
    static let commandCounts = [
        "add": 1_580,
        "caseRename": 710,
        "choose": 911,
        "delete": 965,
        "edit": 975,
        "heldDeleted": 47,
        "heldRows": 22,
        "heldUnlisted": 32,
        "reclass": 50,
        "respell": 69,
        "retest": 4_112,
        "retestUncovered": 397,
        "rowsOnly": 388,
        "select": 4_890,
        "stripHash": 14
    ]
    /// How often each class occurs in the thousand chains, once per chain.
    static let classCounts = [
        ChainGen.secondRun: 876,
        ChainGen.thirdRun: 514,
        ChainGen.severalRuns: 721,
        ChainGen.runDropped: 781,
        ChainGen.runRenumbered: 255,
        ChainGen.copiedAgain: 303,
        ChainGen.suspectDropped: 538,
        ChainGen.suspectRenumbered: 255,
        ChainGen.baseDeleted: 493,
        ChainGen.baseRowsOnly: 300,
        ChainGen.rowsAddedBack: 263,
        ChainGen.baseUnlisted: 312,
        ChainGen.againWith: 794,
        ChainGen.againWithout: 590,
        ChainGen.later(.carried): 876,
        ChainGen.later(.deleted): 574,
        ChainGen.later(.retested): 528,
        ChainGen.later(.unlisted): 468,
        ChainGen.later(.unresolved): 85,
        ChainGen.later(.untested): 492
    ]

    /// The runs of `chain` applied to `base` in turn, each merged onto the
    /// previous one's report, up to the first whose merge is incomplete
    /// (a base the product refuses).
    static func walk(_ chain: MergeChain, base: MergeBase) throws -> [Walked] {
        var walked: [Walked] = []
        for (index, link) in chain.links.enumerated() {
            let run = try walked.last.map { previous in
                try base.applying(link, run: index, after: previous.run, merged: previous.report)
            } ?? base.applying(link)
            let report = MutationMerge(base: run.base, mapper: base.mapper, changes: run.changes)
                .merged(results: run.results, run: run.record, suspects: run.suspects)
                .report
            walked.append(Walked(run: run, report: report))
            guard report.complete else {
                break
            }
        }
        return walked
    }

    @Test("""
        each later run's tree is the previous run's with its commands applied, spelled as the chain says, an edit \
        or an add giving the run's own hash; its base is the previous merge's report at the commit the previous \
        run tested, and its run tests its own commit and names its own suspect test
        """)
    func laterRuns() throws {
        let base = try MergeBase.shared()
        var random = Xoshiro(seed: (13, 14, 15, 16))
        for _ in 0..<Self.draws / 10 {
            let chain = try ChainGen.chains.run(using: &random, limit: 1)
            #expect((ChainGen.fewestRuns...(ChainGen.fewestRuns + 1)).contains(chain.links.count))
            let walked = try Self.walk(chain, base: base)
            let spellings = chain.spellings
            for (index, step) in walked.enumerated() {
                let tree = step.run.tree
                for slot in MergeSlot.allCases {
                    let spelled = MergeBase.spelling(of: slot, in: tree).map { Array($0.utf8) }
                    let expected = spellings[index + 1][slot].map { spelling in
                        Array(MergeChain.path(of: slot, spelled: spelling).utf8)
                    }
                    #expect(spelled == expected, "run \(index + 1), \(slot): \(chain.testDescription)")
                }
                let commit = MergeBase.commit(ofRun: index)
                #expect(step.run.record == nil || step.run.record?.commit == commit)
                guard index > 0 else {
                    continue
                }
                let previous = walked[index - 1]
                #expect(step.run.base.report == previous.report)
                #expect(step.run.base.commit == MergeBase.commit(ofRun: index - 1))
                for (slot, command) in chain.links[index].tree where command == .add || command == .edit {
                    let hash = MergeBase.spelling(of: slot, in: tree).flatMap { tree[$0] }
                    #expect(hash == MergeBase.hash(after: command, inRun: index), "\(command) \(slot)")
                }
                let names = step.run.record == nil ? [] : step.run.suspects.suspectTests.map(\.name)
                #expect(names.allSatisfy { $0 == "flaky\(index + 1)()" })
                #expect(chain.links[index].held.isEmpty)
            }
        }
    }

    @Test("a thousand chains reach each command and each class of a chain an exact number of times")
    func classes() throws {
        let base = try MergeBase.shared()
        var random = Xoshiro(seed: (1, 2, 3, 4))
        var commands: [String: Int] = [:]
        var counts: [String: Int] = [:]
        for _ in 0..<Self.draws {
            let chain = try ChainGen.chains.run(using: &random, limit: 1)
            for link in chain.links {
                for command in link.tree.values {
                    commands[command.rawValue, default: 0] += 1
                }
                for command in link.held.values {
                    commands[command.rawValue, default: 0] += 1
                }
                commands["select", default: 0] += link.selected.count
                for command in link.results.map({ Array($0.commands.values) }) ?? [] {
                    commands[command.rawValue, default: 0] += 1
                }
            }
            let walked = try Self.walk(chain, base: base)
            let labels = walked.enumerated().flatMap { index, step in
                ChainGen.labels(ofRun: index, in: step.run, merged: step.report)
            }
            for label in Set(labels) {
                counts[label, default: 0] += 1
            }
        }

        #expect(commands == Self.commandCounts)
        #expect(counts == Self.classCounts)
    }
}

//
//  CarryGen+Coverage.swift
//  SwiftStatsCoreTests
//
//  The coverage carry's catalogue (design §5.1, M2): perturbations of a
//  held snapshot H and of a rescan S (`CoverageCarryBase`), each compared
//  or ignored as a function of H. `CoverageCarry`'s header and docstrings
//  say what carries: "both scans saw a commit ... and the same tree (both
//  clean, or both dirty with the same hash of the changes), the coverage
//  was mapped by the rule this build maps by and its public functions
//  linked to tests by the rule this build links by, and its records are
//  exactly the new scan's production records, each over the same lines".
//  The checks run in that order, then the held keys in sorted order (gone,
//  or another file, first line or last line), then the least production
//  key H holds no coverage for. So H outside git or S outside git, S's
//  tree flipped or its changes hashed otherwise, and H's `map:` or
//  `links:` rule changed are compared; a production record gone, turned
//  test code, renamed, moved, grown at its start, resized at its end or
//  refiled is compared when H holds coverage of it, and ignored when H
//  holds none (a record H has no coverage of is no record of H's), and so
//  is a production record added or H's coverage row of one removed while
//  S still has it as production code; columns, a record's family
//  evidence (its body hash and lines), test records, types, findings, H's
//  other options and S's own coverage run (failed, skipped as asked for,
//  or skipped by a backfill without tools) are ignored. So a perturbation's
//  label is a function of H as the set leaves it, and of S's production
//  records for a removed row: removing `helper()`'s row and `helper()`
//  from S, or `makeIterator()`'s row and making it test code, carries.
//  Rule strings and H's coverage rows are edits of H (`held.run.options`,
//  the rows the store reads back); the rest act on S. Removing a coverage
//  row is the one held-side command the pure carry can see: the store's
//  others (the collector failed, a row it can't read) are walked through
//  the store (`CoverageHeldCommand`).
//

import PropertyBased
@testable import SwiftStatsCore
import Testing

extension CarryGen {
    /// A perturbation of the coverage carry's held snapshot or rescan.
    enum CoveragePerturbation: CaseIterable, Sendable, CustomTestStringConvertible {
        /// S's getter's columns move; its lines stay.
        case columnsMoved
        /// S's getter's body hash and lines change: family evidence.
        case familyChanged
        /// S gains a finding.
        case findingAdded
        /// H was scanned outside git.
        case heldOutsideGit
        /// H's coverage row of the setter is removed (held-side).
        case heldRowRemoved
        /// H's coverage row of `helper()` is removed (held-side).
        case helperRowRemoved
        /// H's coverage row of `makeIterator()` is removed (held-side).
        case iteratorRowRemoved
        /// H's `links:` rule is another.
        case linksRuleChanged
        /// H's `map:` rule is another.
        case mapRuleChanged
        /// S's uncommitted changes are hashed otherwise.
        case otherChanges
        /// H's `tests:` option is another.
        case otherOptionChanged
        /// S's own coverage run was skipped by a backfill without tools,
        /// which didn't ask for it.
        case ownRunBackfill
        /// S's own coverage run was asked for and failed.
        case ownRunFailed
        /// S's own coverage run was asked for and skipped, as a run whose
        /// `swift` can't be found is.
        case ownRunSkipped
        /// S gains a production record, keyed before every key of H's.
        case recordAdded
        /// S loses `helper()`.
        case recordGone
        /// S's getter starts a line earlier; its last line stays.
        case recordGrown
        /// S's `kit()` moves a line down.
        case recordMoved
        /// S's `describe()` moves to another file.
        case recordRefiled
        /// S's subscript is renamed.
        case recordRenamed
        /// S's `total()` ends a line later.
        case recordResized
        /// S's `makeIterator()` becomes test code.
        case roleChanged
        /// S was scanned outside git.
        case scanOutsideGit
        /// S gains a test record.
        case testRecordAdded
        /// S's `testBag()` moves two lines down.
        case testRecordMoved
        /// S's tree is clean where H's is dirty, or dirty where it is clean.
        case treeFlipped
        /// S's type `Bag` moves a line down.
        case typeMoved

        /// Which snapshot it edits and what.
        var testDescription: String {
            "\(self)"
        }

        /// Whether it is a held-side command: H's stored coverage damaged.
        var isHeldSide: Bool {
            [.heldRowRemoved, .helperRowRemoved, .iteratorRowRemoved].contains(self)
        }

        /// Whether it leaves its target no production record of S's under
        /// the target's key.
        var removesProduction: Bool {
            [.recordGone, .recordRenamed, .roleChanged].contains(self)
        }

        /// The record of the shapes package it edits, if any; one it adds
        /// copies `kit()` or `testBag()`, and edits none.
        var target: CoverageCarryTarget? {
            switch self {
            case .columnsMoved, .familyChanged, .recordGrown:
                return .getter

            case .heldRowRemoved:
                return .setter

            case .recordMoved:
                return .kit

            case .helperRowRemoved, .recordGone:
                return .helper

            case .recordRefiled:
                return .describe

            case .recordRenamed:
                return .subscriptDeclaration

            case .recordResized:
                return .total

            case .iteratorRowRemoved, .roleChanged:
                return .makeIterator

            case .testRecordMoved:
                return .testBag

            case .findingAdded, .heldOutsideGit, .linksRuleChanged, .mapRuleChanged, .otherChanges,
                .otherOptionChanged, .ownRunBackfill, .ownRunFailed, .ownRunSkipped, .recordAdded, .scanOutsideGit,
                .testRecordAdded, .treeFlipped, .typeMoved:
                return nil
            }
        }

        /// What it breaks of `base` when applied with `set` (it among them),
        /// as the refusal should name it; none when the carry ignores it. A
        /// record's change in S is compared when H, as `set`'s held-side
        /// commands leave it, holds coverage of the record; a record added,
        /// or H's coverage row of one removed, is compared when it is
        /// production code of S's, as `set` leaves it, H holds no coverage
        /// of.
        func effects(in base: CoverageCarryBase, among set: [Self]) -> [CarryEffect] {
            let key = target.map(base.key(of:)) ?? ""
            let rowRemoved = set.contains { $0.isHeldSide && $0.target == target }
            let held = base.holds(key) && rowRemoved == false
            switch self {
            case .heldOutsideGit, .scanOutsideGit:
                return [CarryEffect(rank: CarryGen.commitCheck, key: nil, words: CarryGen.noCommit)]

            case .otherChanges, .treeFlipped:
                return [CarryEffect(rank: CarryGen.treeCheck, key: nil, words: CarryGen.otherTree)]

            case .mapRuleChanged:
                return [CarryEffect(rank: CarryGen.mapCheck, key: nil, words: CarryGen.otherMapRule)]

            case .linksRuleChanged:
                return [CarryEffect(rank: CarryGen.linksCheck, key: nil, words: CarryGen.otherLinksRule)]

            case .recordGone, .roleChanged:
                return held ? [CarryEffect(rank: CarryGen.heldKeyCheck, key: key, words: CarryGen.gone)] : []

            case .recordGrown, .recordMoved, .recordRefiled, .recordResized:
                return held ? [CarryEffect(rank: CarryGen.heldKeyCheck, key: key, words: CarryGen.otherLines)] : []

            case .recordRenamed:
                let renamed = CarryGen.renamed(key)
                let added = CarryEffect(rank: CarryGen.addedKeyCheck, key: renamed, words: CarryGen.uncovered)
                return (held ? [CarryEffect(rank: CarryGen.heldKeyCheck, key: key, words: CarryGen.gone)] : [])
                    + (base.holds(renamed) ? [] : [added])

            case .recordAdded:
                let added = CarryEffect(rank: CarryGen.addedKeyCheck, key: CarryGen.addedKey, words: CarryGen.uncovered)
                return base.holds(CarryGen.addedKey) ? [] : [added]

            case .heldRowRemoved, .helperRowRemoved, .iteratorRowRemoved:
                let production = set.contains { $0.removesProduction && $0.target == target } == false
                let effect = CarryEffect(rank: CarryGen.addedKeyCheck, key: key, words: CarryGen.uncovered)
                return base.holds(key) && production ? [effect] : []

            case .columnsMoved, .familyChanged, .findingAdded, .otherOptionChanged, .ownRunBackfill, .ownRunFailed,
                .ownRunSkipped, .testRecordAdded, .testRecordMoved, .typeMoved:
                return []
            }
        }
    }

    /// A held-side command on the store: what becomes of H's stored rows
    /// before the rescan is saved.
    enum CoverageHeldCommand: CaseIterable, Sendable, CustomTestStringConvertible {
        /// H's coverage collector run is recorded as failed.
        case collectorFailed
        /// Nothing: H is stored as it was saved.
        case intact
        /// H's line data of `Kit.swift` is damaged, so its coverage can't
        /// be read.
        case readFailed
        /// H's coverage row of the setter, its line and region totals, is
        /// removed.
        case rowRemoved

        /// The command's name.
        var testDescription: String {
            "\(self)"
        }

        /// The SQL that carries the command out on snapshot `id`, whose
        /// setter is keyed `setterKey`; nil for `intact`.
        func statement(id: Int64, setterKey: String) -> String? {
            switch self {
            case .collectorFailed:
                return "UPDATE collectorRun SET state = 'failed' WHERE snapshotId = \(id) "
                    + "AND name = '\(CoverageAdapter.name)'"

            case .intact:
                return nil

            case .readFailed:
                return "UPDATE coverageLine SET lines = '1:5' WHERE snapshotId = \(id) "
                    + "AND file = 'Sources/Kit/Kit.swift'"

            case .rowRemoved:
                return "DELETE FROM functionCoverage WHERE snapshotId = \(id) AND key = '\(setterKey)'"
            }
        }
    }

    /// The rank of the coverage carry's commit check: first.
    static let commitCheck = 0
    /// The rank of its tree check.
    static let treeCheck = 1
    /// The rank of its `map:` rule check.
    static let mapCheck = 2
    /// The rank of its `links:` rule check.
    static let linksCheck = 3
    /// The rank of its check of each held key, in sorted order.
    static let heldKeyCheck = 4
    /// The rank of its check of the least added production key: last.
    static let addedKeyCheck = 5
    /// What its refusal says when a scan saw no commit.
    static let noCommit = "no git commit"
    /// What it says when the trees differ.
    static let otherTree = "uncommitted changes differ"
    /// What it says when the `map:` rule differs.
    static let otherMapRule = "mapped by another rule"
    /// What it says when the `links:` rule differs.
    static let otherLinksRule = "linked to tests by another rule"
    /// What it says of a held key no record has now.
    static let gone = "names no record now"
    /// What it says of a held key over other lines now.
    static let otherLines = "spans other lines now"
    /// What it says of a production key with no coverage.
    static let uncovered = "has no coverage"
    /// The key of the production record `recordAdded` adds: a free
    /// function in `Kit`, keyed before every key of the shapes package.
    static let addedKey = "Kit::func a() -> Int"

    /// The sets of three to six coverage perturbations the property draws,
    /// with a tree.
    static let coverageCases = draws.map(CoverageCarryCase.init(draw:))

    /// The key `recordRenamed` gives the record keyed `key`: its unlabelled
    /// first argument labelled `position`.
    static func renamed(_ key: String) -> String {
        key.replacingOccurrences(of: "(_:", with: "(position:")
    }
}

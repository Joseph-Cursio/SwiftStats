//
//  CarryGen+Mutation.swift
//  SwiftStatsCoreTests
//
//  The mutation carry's catalogue (design §5.1, M2): perturbations of a
//  held snapshot H and of a rescan S (`MutationCarryBase`), each compared
//  or ignored as a function of H. `MutationCarry`'s header says what
//  carries: "both scans saw a commit and the same tree (both clean, or
//  both dirty with the same hash of the changes), the results were mapped
//  by the rule this build maps by, every record a stored mutant names is a
//  production record of the scan in the same file over the same lines,
//  every production record of the scan was one of the held scan's ...,
//  every scanned file holding mapped mutants has the bytes they were
//  tested on, and no mutant left unmapped because its file wasn't parsed
//  lies in a file the scan now parses". The checks run in that order
//  (design §5.1's table): the state, then the keys some mutant names in
//  sorted order (gone, or another file, first line or last line), then the
//  least production key H's spans don't hold, then the files holding
//  mapped mutants (placed in a record, a type or a file) by NFC path (not
//  scanned, or other bytes), then the least NFC path of a file now scanned
//  that holds a mutant unmapped because its file was excluded or not
//  parsed. So H outside git or S outside git, S's tree flipped or its
//  changes hashed otherwise, and H's `map:` rule changed are compared; a
//  production record gone, turned test code, renamed, moved, grown at its
//  start, resized at its end or refiled is compared when one of H's
//  mutants names it, and ignored when none does; a production record
//  added is compared; a file's bytes changed or the file unscanned is
//  compared when H holds a mapped mutant in it (`Secrets.swift` and
//  `Bom.swift` hold mutants placed in records, `Café.swift` and
//  `Caff.swift` mutants placed in the file, `Limits.swift` only a mutant
//  placed in its type); a file now scanned (`Excluded.swift`,
//  `Latin1.swift`) is compared when H holds a mutant unmapped as excluded
//  or not parsed in it; columns, records no mutant names, test records,
//  files holding no mapped mutant (one with no mutant, one whose mutant
//  was dropped), H's other options and S's own run (asked for and failed
//  or skipped, or skipped by a backfill without tools, which didn't ask
//  for it) are ignored. The refusal reads only S's git state, records
//  and files, so S's types and findings can't reach it, and the catalogue
//  doesn't perturb them, nor a record's family evidence. Rule strings and
//  H's mutants are edits of H (`held.run.options`, the rows the store
//  reads back); the rest act on S.
//  A held-side command removes some of H's mutants: the rows hold the
//  results whole, their records and counts worked out from the mutants
//  (`MutationRows`' header), so the carry can't see a removed row, and
//  each is ignored, but it makes ignored the S-side perturbation that
//  touches what the removed mutants named (`anyLarge(_:)` moved,
//  `Secrets.swift`'s bytes, `Excluded.swift` scanned). The store's other
//  held-side commands (the collector failed, its scan row gone, a row it
//  can't read) are walked through the store (`MutationHeldCommand`, in
//  `CarryGen+MutationHeld.swift`).
//

import PropertyBased
@testable import SwiftStatsCore
import Testing

extension CarryGen {
    /// The mutation carry's checks, in its order; the raw value is the
    /// rank (`CarryEffect.rank`).
    enum MutationCheck: Int, CaseIterable {
        /// Both scans saw a commit.
        case commit
        /// Both saw the same tree.
        case tree
        /// H's `map:` rule is this build's.
        case map
        /// Each key a mutant names, in sorted order.
        case heldKey
        /// The least production key H's spans don't hold.
        case addedKey
        /// Each file holding mapped mutants, by NFC path.
        case file
        /// The least NFC path of a scanned file holding an unparsed mutant.
        case unparsed
    }

    /// A perturbation of the mutation carry's held snapshot or rescan.
    enum MutationPerturbation: CaseIterable, Sendable, CustomTestStringConvertible {
        /// S's `Café.swift` holds other bytes.
        case cafeChanged
        /// S's `Caff.swift` holds other bytes.
        case caffChanged
        /// S's `Counter.doubled()`'s columns move; its lines stay.
        case columnsMoved
        /// S scans the file of the mutant the mapping dropped.
        case droppedFileScanned
        /// H's mutant unmapped in `Excluded.swift` is removed (held-side).
        case excludedRowRemoved
        /// S's `Secrets.swift` holds other bytes.
        case fileChanged
        /// S doesn't scan `Bom.swift`.
        case fileUnscanned
        /// H was scanned outside git.
        case heldOutsideGit
        /// H's mutants naming `anyLarge(_:)` are removed (held-side).
        case largeRowsRemoved
        /// S gains a production record, keyed after every key.
        case lateRecordAdded
        /// S scans `Latin1.swift`, which it didn't parse.
        case latinScanned
        /// H's `map:` rule is another.
        case mapRuleChanged
        /// S's uncommitted changes are hashed otherwise.
        case otherChanges
        /// H's `coverage:` option is another.
        case otherOptionChanged
        /// S's own SwiftMutator run was skipped by a backfill without
        /// tools: not asked for.
        case ownRunBackfill
        /// S's own SwiftMutator run was asked for and failed.
        case ownRunFailed
        /// S's own SwiftMutator run was asked for and skipped.
        case ownRunSkipped
        /// S gains a production record, keyed before every key a mutant
        /// names.
        case recordAdded
        /// S loses `neverCalled()`.
        case recordGone
        /// S's `bomSecond()` starts a line earlier; its last line stays.
        case recordGrown
        /// S's `anyLarge(_:)` moves a line down.
        case recordMoved
        /// S's `fromHelper()` moves to another file.
        case recordRefiled
        /// S's `describe(_: Int)` is renamed.
        case recordRenamed
        /// S's `platform()` ends a line later.
        case recordResized
        /// S's `onlyKit()` becomes test code.
        case roleChanged
        /// S was scanned outside git.
        case scanOutsideGit
        /// H's mutant naming `secondSecret()`, its file's only one, is
        /// removed (held-side).
        case secretRowRemoved
        /// S gains a test record.
        case testRecordAdded
        /// S's tree is clean where H's is dirty, or dirty where it is clean.
        case treeFlipped
        /// S's `Limits.swift`, whose one mutant is placed in its type,
        /// holds other bytes.
        case typedFileChanged
        /// S's `Unlinked.swift`, which holds no mapped mutant, holds other
        /// bytes.
        case unlinkedFileChanged
        /// S's `Counter.init()`, which no mutant names, moves a line down.
        case unnamedMoved
        /// S scans `Excluded.swift`, which the configuration excluded.
        case unparsedScanned

        /// Which snapshot it edits and what.
        var testDescription: String {
            "\(self)"
        }

        /// Whether it is a held-side command: H's stored mutants removed.
        var isHeldSide: Bool {
            [.excludedRowRemoved, .largeRowsRemoved, .secretRowRemoved].contains(self)
        }

        /// The record of the Coverage fixture it edits, or whose mutants
        /// it removes, if any; one it adds copies `exeHelper(_:)`,
        /// `unlinked()` or
        /// `addsAndDoubles()`, and edits none.
        var target: MutationCarryTarget? {
            switch self {
            case .columnsMoved:
                return .doubled

            case .largeRowsRemoved, .recordMoved:
                return .anyLarge

            case .recordGone:
                return .neverCalled

            case .recordGrown:
                return .bomSecond

            case .recordRefiled:
                return .fromHelper

            case .recordRenamed:
                return .describeInt

            case .recordResized:
                return .platform

            case .roleChanged:
                return .onlyKit

            case .secretRowRemoved:
                return .secondSecret

            case .unnamedMoved:
                return .counterInit

            default:
                return nil
            }
        }

        /// The file it edits in S, or whose mutant it removes from H, if
        /// any, as S spells it.
        var file: String? {
            switch self {
            case .cafeChanged:
                return MutationCarryBase.precomposed

            case .caffChanged:
                return MutationCarryBase.caff

            case .droppedFileScanned:
                return CarryGen.droppedFile

            case .excludedRowRemoved, .unparsedScanned:
                return CarryGen.excludedFile

            case .latinScanned:
                return MutationCarryBase.latin1

            case .fileChanged, .secretRowRemoved:
                return CarryGen.secretsFile

            case .fileUnscanned:
                return CarryGen.bomFile

            case .typedFileChanged:
                return MutationCarryBase.typed

            case .unlinkedFileChanged:
                return CarryGen.unlinkedFile

            default:
                return nil
            }
        }

        /// The check it fails when the carry compares it, and the words of
        /// the reason; nil for a perturbation the carry never compares. A
        /// renamed or added record has its own effects.
        private var failure: (CarryGen.MutationCheck, String)? {
            switch self {
            case .heldOutsideGit, .scanOutsideGit:
                return (.commit, CarryGen.noCommit)

            case .otherChanges, .treeFlipped:
                return (.tree, CarryGen.otherTree)

            case .mapRuleChanged:
                return (.map, CarryGen.otherMapRule)

            case .recordGone, .roleChanged:
                return (.heldKey, CarryGen.gone)

            case .recordGrown, .recordMoved, .recordRefiled, .recordResized, .unnamedMoved:
                return (.heldKey, CarryGen.otherLines)

            case .cafeChanged, .caffChanged, .fileChanged, .typedFileChanged, .unlinkedFileChanged:
                return (.file, CarryGen.otherBytes)

            case .fileUnscanned:
                return (.file, CarryGen.unscanned)

            case .droppedFileScanned, .latinScanned, .unparsedScanned:
                return (.unparsed, CarryGen.unmappedScanned)

            case .columnsMoved, .excludedRowRemoved, .largeRowsRemoved, .otherOptionChanged, .ownRunBackfill,
                .ownRunFailed, .ownRunSkipped, .lateRecordAdded, .recordAdded, .recordRenamed, .secretRowRemoved,
                .testRecordAdded:
                return nil
            }
        }

        /// Whether, as a held-side command, it removes `mutant` from H.
        func removes(_ mutant: Mutant) -> Bool {
            switch self {
            case .largeRowsRemoved, .secretRowRemoved:
                return mutant.place == .record && mutant.owner == target?.key

            case .excludedRowRemoved:
                return mutant.place == .unmapped && mutant.path == file

            default:
                return false
            }
        }

        /// What it breaks of `base` when applied with `set` (it among
        /// them), as the refusal should name it; none when the carry
        /// ignores it. A record's change is compared when one of H's
        /// mutants, as `set`'s held-side commands leave them, names it; a
        /// file's when one of them is placed in it (a record, a type or the
        /// file), or for a file now scanned, unmapped in it as excluded or
        /// not parsed; an added production key when H's spans don't hold
        /// it (`MutationCarryBase.HeldView`). The key named is S's path,
        /// spelled in NFC.
        func effects(in base: MutationCarryBase, among set: [Self]) -> [CarryEffect] {
            let held = base.left(by: set).view
            let key = target?.key ?? ""
            switch self {
            case .recordRenamed:
                let renamed = CarryGen.renamed(key)
                let added = CarryGen.effect(.addedKey, key: renamed, words: CarryGen.unresulted)
                return (held.named.contains(key) ? [CarryGen.effect(.heldKey, key: key, words: CarryGen.gone)] : [])
                    + (base.held.spans[renamed] == nil ? [added] : [])

            case .lateRecordAdded, .recordAdded:
                let added = self == .recordAdded ? CarryGen.mutationAddedKey : CarryGen.mutationLateKey
                let effect = CarryGen.effect(.addedKey, key: added, words: CarryGen.unresulted)
                return base.held.spans[added] == nil ? [effect] : []

            default:
                guard let (check, words) = failure, isCompared(by: held) else {
                    return []
                }
                let named = check.rawValue < CarryGen.MutationCheck.heldKey.rawValue ? nil : target?.key ?? file
                return [CarryGen.effect(check, key: named, words: words)]
            }
        }

        /// Whether the carry compares it, given what H's mutants say it
        /// compares, `held`: a state change always; a record's change when
        /// a mutant names the record; a file's when it holds mapped
        /// mutants, or, for a file now scanned, unparsed ones.
        private func isCompared(by held: MutationCarryBase.HeldView) -> Bool {
            switch failure?.0 {
            case .heldKey:
                return held.named.contains(target?.key ?? "")

            case .file:
                return held.mapped.contains(file ?? "")

            case .unparsed:
                return held.unparsed.contains(file ?? "")

            case .commit, .tree, .map, .addedKey, nil:
                return true
            }
        }
    }

    /// `Secrets.swift`, whose one mutant names its one record.
    static let secretsFile = "Sources/Probe/Secrets.swift"
    /// `Bom.swift`, which holds mapped mutants.
    static let bomFile = "Sources/Probe/Bom.swift"
    /// `Unlinked.swift`, which holds no mapped mutant (one unmapped as its
    /// file changed).
    static let unlinkedFile = "Sources/Unlinked/Unlinked.swift"
    /// `Excluded.swift`, which the configuration excludes, holding a
    /// mutant unmapped as excluded.
    static let excludedFile = "Sources/Probe/Excluded.swift"
    /// The nested package's file, whose mutant the mapping dropped.
    static let droppedFile = "Nested/Helper/Sources/Helper/Helper.swift"
    /// What the mutation carry's refusal says of a production key H's
    /// spans don't hold.
    static let unresulted = "has no mutation results"
    /// What it says of a file holding mapped mutants that isn't scanned.
    static let unscanned = "isn't scanned now"
    /// What it says of a file holding mapped mutants with other bytes.
    static let otherBytes = "holds other bytes now"
    /// What it says of a scanned file holding unparsed mutants.
    static let unmappedScanned = "is scanned now, but its mutants weren't mapped"
    /// The key of the production record `recordAdded` adds: a free
    /// function in `Exe`, keyed before every key a mutant names.
    static let mutationAddedKey = "Exe::func a() -> Int"
    /// The key of the production record `lateRecordAdded` adds: a free
    /// function in `Unlinked`, keyed after every key of H's, so a set
    /// adding both names `mutationAddedKey`.
    static let mutationLateKey = "Unlinked::func z() -> Int"

    /// The sets of three to six mutation perturbations the property draws,
    /// with a tree.
    static let mutationCases = draws.map(MutationCarryCase.init(draw:))

    /// The effect of the mutation carry's `check` failing, naming `key`.
    static func effect(_ check: MutationCheck, key: String?, words: String) -> CarryEffect {
        CarryEffect(rank: check.rawValue, key: key, words: words)
    }
}

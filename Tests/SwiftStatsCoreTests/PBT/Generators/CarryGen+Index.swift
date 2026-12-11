//
//  CarryGen+Index.swift
//  SwiftStatsCoreTests
//
//  The index carry's catalogue (design §5.1, M2): perturbations of a held
//  snapshot H and of a rescan S (`IndexCarryBase`), each compared or
//  ignored as a function of H. `IndexCarry`'s header says what carries,
//  "checked in this order: both scans saw a commit; the tree is the same
//  ...; every rule the results were collected under is this build's
//  (`build`'s `map:` and `warnings:`, `index`'s `units:`, `usr:`,
//  `references:`, `types:` and, from M7b, `edges:`, `periphery`'s
//  `classes:` and `map:`; a
//  reader that was skipped or failed has none to compare); the records are
//  the same, of every role, each over the same full span, in the same
//  family and owned by the same type, every family the held family and
//  family-type references name being a family of the rescan ..., and so
//  are the type records with their spans; and every scanned file has the
//  bytes the build hashed, with no file scanned now that wasn't then, or
//  the other way round". `recordsRefusal`'s, `typesRefusal`'s and
//  `filesRefusal`'s docstrings give the order within: each held key in
//  sorted order (gone, then its file, span, family and owning type), then
//  the least added key, then the least gone family id; each type gone or
//  over another span, in order (by file, then name), then a type added;
//  each scanned file by path (new, or other bytes), then the least path no
//  longer scanned. So H outside git or S outside git, S's tree flipped or
//  its changes hashed otherwise, and each of the nine rules changed in H
//  (the build's always, the index's while the index ran, periphery's
//  while periphery ran; `edges:` changed by its option's absence, as in
//  a run from before M7b, refused as collected without the rule) are
//  compared; a record of any role gone, in
//  another file, moved, its start column moved, resized, out of its
//  family or into another, or owned by another type (or by a type in
//  another file), a record renamed, and a record of any role added are
//  compared; a family gone from S that H's family references name at
//  either end, or its family-type references name (while the index ran),
//  is compared; a type gone (two of one file, declared in an order other
//  than their names'), moved, moved into another file under its name
//  (gone from its file, as `typesRefusal` words a type no type of its
//  module, name and file is left for, and added in the other) or added
//  (two added, in files whose order differs from their names') is
//  compared; a file changed, added or
//  no longer scanned (two no longer scanned), or a file whose hash H's
//  index lacks (while the index ran), is compared; a
//  record's role and metrics, a file's line counts, a type's metrics,
//  findings' text (H's `swiftc` finding, S's finding of another tool),
//  H's index results other than the families its references name, a
//  family reference naming a family S has, H's index `reader:` option and
//  S's own build (asked for and failed or skipped, or skipped by a
//  backfill without tools, which didn't ask for it) are ignored. Rule
//  strings, family references,
//  hashes, findings and index results of H's are edits of H (its runs'
//  options, its index block); a family is gone only by such an edit, since
//  perturbing S's families trips "belongs to another family" first. The
//  rest act on S.
//  A held-side command fails one of H's readers, its rows gone (the store
//  walk checks that the store reads the index's back so), or skips it, as
//  a scan does whose reader is disabled or whose tool isn't installed (no
//  version, no options, no rows: `AdapterResult.skipped`): each is
//  ignored, but the index's makes ignored its five rules, the family
//  references and the missing hash (the files then being the stored
//  scan's), and periphery's its two rules. The store's other
//  held-side commands (the build failed, a type-check total's row
//  removed, rows it can't read) are walked through the store
//  (`IndexHeldCommand`, in `CarryGen+IndexHeld.swift`).
//

import PropertyBased
@testable import SwiftStatsCore
import Testing

extension CarryGen {
    /// A perturbation of the index carry's held snapshot or rescan.
    enum IndexPerturbation: CaseIterable, Sendable, CustomTestStringConvertible {
        /// S's `alpha()` moves a line down.
        case alphaShifted
        /// S doesn't scan `Blank.swift`, before `Empty.swift` by path.
        case blankUnscanned
        /// H's build `map:` rule is another.
        case buildMapRule
        /// H's build `warnings:` rule is another.
        case buildWarningsRule
        /// S's `inner()` is no longer local to `open()`.
        case familyChanged
        /// H's family references name a family S lacks.
        case familyGone
        /// H's family references name `gamma()`'s family, which S has.
        case familyKept
        /// S scans `New.swift`, which H didn't.
        case fileAdded
        /// S's `More.swift` holds other bytes.
        case fileChanged
        /// S's `Lib.swift` has other line counts, its bytes the same.
        case fileLinesChanged
        /// S doesn't scan `Empty.swift`.
        case fileUnscanned
        /// H's family references come from a family S lacks, to one it
        /// has.
        case fromFamilyGone
        /// H's `swiftc` finding says something else.
        case heldFindingChanged
        /// H's index has no hash for `Shapes.swift`.
        case heldHashMissing
        /// H was scanned outside git.
        case heldOutsideGit
        /// H's index gives `open()` another USR.
        case heldUSRChanged
        /// S's `inner()` moves a line down.
        case innerShifted
        /// H's index has no `edges:` rule, as a run from before M7b has
        /// none.
        case indexEdgesRule
        /// H's index run failed, leaving no rows (held-side).
        case indexFailed
        /// H's index `references:` rule is another.
        case indexReferencesRule
        /// H's index run was skipped, leaving no rows (held-side).
        case indexSkipped
        /// H's index `types:` rule is another.
        case indexTypesRule
        /// H's index `units:` rule is another.
        case indexUnitsRule
        /// H's index `usr:` rule is another.
        case indexUSRRule
        /// S gains a production record, keyed after the other added keys.
        case lateRecordAdded
        /// S's `Alpha.size` setter's metrics change.
        case metricsChanged
        /// S's `open()` moves a line down.
        case openShifted
        /// S's uncommitted changes are hashed otherwise.
        case otherChanges
        /// S's own build was skipped by a backfill without tools: not
        /// asked for.
        case ownBuildBackfill
        /// S's own build was asked for and failed.
        case ownBuildFailed
        /// S's own build was asked for and skipped.
        case ownBuildSkipped
        /// H's periphery `classes:` rule is another.
        case peripheryClassesRule
        /// S's `Hidden.peek()` is nested in `Alpha.area()`, so in its
        /// family.
        case peekNested
        /// H's periphery run failed, leaving no rows (held-side).
        case peripheryFailed
        /// H's periphery `map:` rule is another.
        case peripheryMapRule
        /// H's periphery run was skipped, leaving no rows (held-side).
        case peripherySkipped
        /// H's index `reader:` option is another.
        case readerOptionChanged
        /// S gains a production record, keyed before every key.
        case recordAdded
        /// S's `gamma()` starts a column later.
        case recordColumn
        /// S loses `two()`.
        case recordGone
        /// S's `alpha()` moves to another file.
        case recordRefiled
        /// S's `delta(_:)` is renamed.
        case recordRenamed
        /// S's `Alpha.area()` ends a line later.
        case recordResized
        /// S's `testTwo()` becomes production code.
        case roleChanged
        /// S gains a finding of a tool outside the T1 group.
        case scanFindingAdded
        /// S was scanned outside git.
        case scanOutsideGit
        /// S gains a record of the test target.
        case testRecordAdded
        /// S's `testOne()` moves a line down.
        case testRecordMoved
        /// S's tree is clean where H's is dirty, or dirty where it is clean.
        case treeFlipped
        /// S gains a type, `Extra`, in `More.swift`.
        case typeAdded
        /// S gains a type, `Zebra`, in `Lib.swift`: before `Extra` by file,
        /// after it by name.
        case typeAddedEarlier
        /// S's `open()` is owned by another type.
        case typeChanged
        /// S's `Hidden.peek()` is owned by a type in another file.
        case typeFileChanged
        /// H's family-type references name a family S lacks.
        case typeFamilyGone
        /// S loses the type `Alpha`, in `Shapes.swift`.
        case typeGone
        /// S loses the type `Beta`, in `Shapes.swift`: declared after
        /// `Hidden`, before it by name.
        case typeGoneLater
        /// S's `Hidden`'s member count and conformances change.
        case typeMetricsChanged
        /// S's type `Box`, in `Lib.swift`, moves a line down.
        case typeMoved
        /// S's type `Hidden` moves from `Shapes.swift` to another file,
        /// under the same module and name, over the same span.
        case typeRefiled

        /// Which snapshot it edits and what.
        var testDescription: String {
            "\(self)"
        }

        /// Whether it is a held-side command: one of H's readers failed or
        /// was skipped.
        var isHeldSide: Bool {
            [.indexFailed, .indexSkipped, .peripheryFailed, .peripherySkipped].contains(self)
        }

        /// The rule of H's it changes, if any.
        var rule: IndexRule? {
            CarryGen.indexRules[self]
        }

        /// The record it edits in S, if any; one it adds copies a record
        /// and edits none.
        var target: IndexCarryTarget? {
            let targets: [Self: IndexCarryTarget] = [
                .alphaShifted: .alpha, .recordRefiled: .alpha, .familyChanged: .inner, .innerShifted: .inner,
                .metricsChanged: .sizeSetter, .openShifted: .open, .typeChanged: .open, .peekNested: .peek,
                .typeFileChanged: .peek, .recordColumn: .gamma, .recordGone: .two, .recordRenamed: .delta,
                .recordResized: .area, .roleChanged: .testTwo, .testRecordMoved: .testOne
            ]
            return targets[self]
        }

        /// The held key's field it changes, when it changes one of a
        /// record H holds.
        var field: IndexField? {
            switch self {
            case .recordGone, .recordRenamed:
                return .gone

            case .recordRefiled:
                return .file

            case .alphaShifted, .innerShifted, .openShifted, .recordColumn, .recordResized, .testRecordMoved:
                return .span

            case .familyChanged, .peekNested:
                return .family

            case .typeChanged, .typeFileChanged:
                return .type

            default:
                return nil
            }
        }

        /// The file whose types, or whose scan record or hash, it edits, if
        /// any.
        var file: String? {
            switch self {
            case .fileChanged, .typeAdded:
                return IndexCarryBase.moreFile

            case .fileAdded:
                return IndexCarryBase.newFile

            case .fileLinesChanged, .typeAddedEarlier, .typeMoved:
                return IndexCarryBase.libFile

            case .fileUnscanned:
                return IndexCarryBase.emptyFile

            case .blankUnscanned:
                return IndexCarryBase.blankFile

            case .heldHashMissing, .typeGone, .typeGoneLater, .typeMetricsChanged, .typeRefiled:
                return IndexCarryBase.shapesFile

            default:
                return nil
            }
        }

        /// The key its refusal names when it fails a check past the state:
        /// the record's key, the family id, or the file of the type or
        /// file.
        private var namedKey: String? {
            switch self {
            case .familyGone:
                return IndexCarryBase.vanishedFamily

            case .fromFamilyGone:
                return IndexCarryBase.departedFamily

            case .typeFamilyGone:
                return IndexCarryBase.absentFamily

            default:
                return target?.key ?? file
            }
        }

        /// The check it fails when the carry compares it, and the words of
        /// the reason; nil for a perturbation the carry never compares. A
        /// renamed or added record has its own effects.
        private var failure: (IndexCheck, String)? {
            switch self {
            case .heldOutsideGit, .scanOutsideGit:
                return (.commit, CarryGen.noCommit)

            case .otherChanges, .treeFlipped:
                return (.tree, CarryGen.otherTree)

            case .familyGone, .fromFamilyGone, .typeFamilyGone:
                return (.family, CarryGen.goneNow)

            case .fileAdded:
                return (.file, CarryGen.newlyScanned)

            case .fileChanged, .heldHashMissing:
                return (.file, CarryGen.otherBytes)

            case .blankUnscanned, .fileUnscanned:
                return (.fileGone, CarryGen.unscanned)

            default:
                if let rule {
                    return (rule.check, CarryGen.otherRule(rule.collector, rule.lead, missing: rule.isMissing))
                }
                return field.map { (.heldKey, CarryGen.fieldWords[$0] ?? "") }
            }
        }

        /// What it breaks of `base` when applied with `set` (it among
        /// them), as the refusal should name it; none when the carry
        /// ignores it. A rule is compared while its reader ran in H, as
        /// `set`'s held-side commands leave it; a family reference and a
        /// missing hash while the index ran; a key S has and H doesn't is
        /// added; anything else the carry compares always.
        func effects(in base: IndexCarryBase, among set: [Self]) -> [CarryEffect] {
            switch self {
            case .recordRenamed:
                let key = IndexCarryTarget.delta.key
                let renamed = CarryGen.renamed(key)
                let added = CarryEffect(rank: IndexCheck.addedKey.rawValue, key: renamed, words: CarryGen.unindexed)
                return [CarryGen.effect(.gone, key: key)] + (base.held.records[renamed] == nil ? [added] : [])

            case .lateRecordAdded, .recordAdded, .testRecordAdded:
                let key = IndexCarryBase.addedKeys[self] ?? ""
                let effect = CarryEffect(rank: IndexCheck.addedKey.rawValue, key: key, words: CarryGen.unindexed)
                return base.held.records[key] == nil ? [effect] : []

            case .typeAdded, .typeAddedEarlier, .typeGone, .typeGoneLater, .typeMoved, .typeRefiled:
                return CarryGen.typeEffects(of: self)

            default:
                guard let (check, words) = failure, isCompared(by: base.view(by: set), in: base) else {
                    return []
                }
                let key = check.rawValue < IndexCheck.heldKey.rawValue ? nil : namedKey
                return [CarryEffect(rank: check.rawValue, key: key, words: words, field: field?.rawValue ?? 0)]
            }
        }

        /// Whether the carry compares it, given which of H's readers ran,
        /// `view`: a reader's rule, a family reference and a missing hash
        /// only while their reader ran (the build's rules always: H holds
        /// nothing when its build didn't run); a held key's field while H
        /// holds the key; anything else always.
        private func isCompared(by view: IndexCarryBase.HeldView, in base: IndexCarryBase) -> Bool {
            let indexGave: [Self] = [.familyGone, .fromFamilyGone, .heldHashMissing, .typeFamilyGone]
            if indexGave.contains(self) || rule?.collector == IndexAdapter.name {
                return view.indexRan
            }
            if rule?.collector == PeripheryAdapter.name {
                return view.peripheryRan
            }
            return target.map { base.held.records[$0.key] != nil } ?? true
        }
    }

    /// The sets of three to six index perturbations the property draws,
    /// with a tree.
    static let indexCases = draws.map(IndexCarryCase.init(draw:))
}

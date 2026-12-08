//
//  MergeModel.swift
//  SwiftStatsCoreTests
//
//  What a `--since` merge makes of each path (M6 design §6.1, test design
//  §5.2, M1), restated from the header comment of `MutationMerge.swift`
//  and the dispositions' docstrings (`MutationFileDisposition`), never from
//  the merge's code. Paths are compared in NFC. A path exists when the new
//  tree holds it, and the new tree is Swift files only (the run's header's
//  tree, or SwiftStats' hash of each Swift file of the copy). A path of the
//  base's tree the new tree lacks is deleted; the base's tree is its files
//  but those it lists as deleted (a deleted entry has no hash, so the merge
//  keeps the entries with one). A production path the run chose, or any
//  path of the new tree the run has a mutant in, production or not, is
//  retested, one that isn't production listed untested. A run that wrote
//  no results file tested nothing, so a production path its selection
//  holds is unlisted. Any other path whose hash is the base's keeps the
//  base's rows, carried (a path the base held unlisted stays so), unless
//  one of its base rows has no file hash, or it is a production path the
//  base held untested (moved into a production target since): a
//  production path among those, and a production path whose hash changed
//  or the base lacks, is unresolved. An unchanged path the base held as
//  production that isn't one now keeps none of its rows, and any other
//  path that isn't production is untested (a test file, another
//  package's, a build product), one with a hashless base row included. A
//  path in neither tree has no entry: its base rows are kept when the run
//  has no mutant in it, and dropped for the run's when it has one (the run
//  tested it, as `MutationMerge+Paths.isRowsOnly` says). Test paths the selection
//  holds, and test paths deleted since the base, are marked. An entry's
//  hash is the new tree's, and a deleted path's none (`MutationFile.sha256`:
//  "nil for a deleted path"). The results
//  are complete exactly when the run's are (or it wrote none) and no path
//  is unresolved. Classes come from the package's targets as the test
//  writes them (`MappingHarness.mutationTargets`), never from the merge's
//  mapper: a Swift path under a production target's folder is production,
//  under a test target's a test path, and any other (the manifest, a file
//  in no target's folder, a build product under `.build`) neither.
//
//  Two of those rules are the header's as amended on 2026-12-02, where it
//  had left the reading open: a path that isn't production with a fresh
//  result is retested, so its base rows give way to the run's; and a
//  hashless base row stops any path being carried, not only a production
//  one. The generator reaches neither, since no full run does: it draws
//  fresh results on production paths only (SwiftMutator mutates
//  production files, `MergeSlot.resultCommands`) and strips hashes from
//  production paths' rows only (`MergeSlot.heldCommands`), so
//  `MergeModelTests` pins the model on both, and `MutationMergePBT`'s
//  examples `freshTestPathRetested` and `hashlessTestRowDropped` pin the
//  merge itself on them.
//

import Foundation
@testable import SwiftStatsCore
import Testing

/// What a `--since` merge makes of each path, as its header says.
enum MergeModel {
    /// A path's class, as the package's targets place it.
    enum PathClass: String, Sendable {
        /// Neither: the manifest, a file in no target's folder, a build
        /// product.
        case neither
        /// Under a production target's folder.
        case production
        /// Under a test target's folder.
        case test
    }

    /// What became of a path: the header's six outcomes.
    enum Outcome: String, CaseIterable, Sendable {
        /// Unchanged: the base's rows kept.
        case carried
        /// In the base's tree, gone from the new one.
        case deleted
        /// Retested by the run.
        case retested
        /// A production path the selection holds, when the run wrote no
        /// results file.
        case unlisted
        /// A production path neither retested, unlisted nor carried.
        case unresolved
        /// Not a production path, neither retested nor carried: none of its
        /// rows kept.
        case untested
    }

    /// The base's entry for a path.
    struct Listed: Hashable, Sendable {
        /// The path as the base spells it.
        let spelling: String
        /// Its hash; nil for a deleted path.
        let sha256: String?
        /// Its disposition in the base.
        let disposition: MutationFileDisposition
    }

    /// The new tree's entry for a path.
    struct Current: Hashable, Sendable {
        /// The path as the new tree spells it.
        let spelling: String
        /// Its hash.
        let sha256: String
    }

    /// What the header says decides one path's outcome.
    struct PathState: Hashable, Sendable {
        /// The base's entry, nil when the base lists none.
        let listed: Listed?
        /// The class of the base's spelling, `.neither` with no entry.
        let listedClass: PathClass
        /// How many base rows the path has.
        let rows: Int
        /// How many of them have no file hash.
        let hashlessRows: Int
        /// The new tree's entry, nil when the new tree lacks the path.
        let current: Current?
        /// The class of the new tree's spelling, `.neither` with no entry.
        let currentClass: PathClass
        /// Whether SwiftMutator's selection holds the path.
        let selected: Bool
        /// Whether the run chose it.
        let chosen: Bool
        /// Whether the run has a mutant in it.
        let fresh: Bool
        /// Whether the run wrote a results file.
        let ranWithResults: Bool
    }

    /// What a run that wrote a results file chose, has mutants in, whether
    /// its results are complete, and its header's tree.
    struct RunResults: Hashable, Sendable {
        /// The paths it chose.
        let chosen: [String]
        /// The paths it has a mutant in, tested or not covered.
        let fresh: [String]
        /// Whether its results are complete.
        let complete: Bool
        /// Its last header's tree: the new tree.
        let tree: [String: String]
    }

    /// What the merged tree says of a path that has an entry.
    struct Entry: Hashable, Sendable, CustomTestStringConvertible {
        /// The hex digits of a hash a failure report shows.
        static let shownHash = 8

        /// The path as the entry spells it.
        let spelling: String
        /// Its hash; nil for a deleted path.
        let sha256: String?
        /// Its disposition.
        let disposition: MutationFileDisposition
        /// Whether it is marked a changed test file.
        let marked: Bool

        /// The entry, for a failure report: its spelling, the start of its
        /// hash, its disposition and its mark.
        var testDescription: String {
            let hash = sha256.map { "hash \($0.prefix(Self.shownHash))" } ?? "no hash"
            return "\(PBTTrace.ascii(spelling)) \(hash) \(disposition.rawValue)\(marked ? " (changed test)" : "")"
        }
    }

    /// The dispositions a base gives production paths; a base gives every
    /// other path `untested` (`MutationFileDisposition`'s docstrings) and
    /// leaves deleted ones out of its tree.
    static let productionDispositions: Set<MutationFileDisposition> = [.carried, .tested, .unlisted, .unresolved]
    /// What a Swift file's name ends with.
    static let swiftSuffix = ".swift"
    /// The folder a build product lies under, at any depth.
    static let buildFolder = ".build"

    /// The class of the Swift path `path` among `targets`: production under
    /// a production target's folder, test under a test target's, neither
    /// outside every target's folder or under a `.build` folder.
    static func pathClass(_ path: String, targets: [DescribedTarget]) -> PathClass {
        if path.split(separator: "/").contains(Substring(buildFolder)) {
            return .neither
        }
        guard let target = targets.first(where: { path.hasPrefix($0.path + "/") }) else {
            return .neither
        }
        return target.type == "test" ? .test : .production
    }

    /// The base tree's entry in `state`: the base's entry unless it is
    /// listed deleted (or, as the merge reads a deleted entry, has no hash);
    /// nil otherwise.
    static func treeEntry(_ state: PathState) -> Listed? {
        state.listed.flatMap { listed in
            listed.disposition == .deleted || listed.sha256 == nil ? nil : listed
        }
    }

    /// What becomes of the path in `state`; nil when it is in neither tree,
    /// so it has no entry.
    static func outcome(of state: PathState) -> Outcome? {
        let held = treeEntry(state)
        guard let current = state.current else {
            return held == nil ? nil : .deleted
        }
        let isProduction = state.currentClass == .production
        if state.fresh || (isProduction && state.chosen) {
            return .retested
        }
        if state.ranWithResults == false, isProduction, state.selected {
            return .unlisted
        }
        let carries = held?.sha256 == current.sha256 && state.hashlessRows == 0
        let heldAsProduction = held.map { productionDispositions.contains($0.disposition) } ?? false
        if isProduction {
            return carries && heldAsProduction ? .carried : .unresolved
        }
        return carries && heldAsProduction == false ? .carried : .untested
    }

    /// The disposition `outcome`, of the path in `state`, gives its entry:
    /// a carried production path stays unlisted when the base held it so
    /// and is carried otherwise, and a carried or retested path that isn't
    /// production is untested.
    static func disposition(of outcome: Outcome, in state: PathState) -> MutationFileDisposition {
        switch outcome {
        case .carried:
            guard state.currentClass == .production else {
                return .untested
            }
            return treeEntry(state)?.disposition == .unlisted ? .unlisted : .carried

        case .deleted:
            return .deleted

        case .retested:
            return state.currentClass == .production ? .tested : .untested

        case .unlisted:
            return .unlisted

        case .unresolved:
            return .unresolved

        case .untested:
            return .untested
        }
    }

    /// The entry of the path in `state`, nil when it has none: spelled and
    /// hashed as the new tree has it, else spelled as the base with no
    /// hash; marked when it is a test path the selection holds or a test
    /// path deleted since the base.
    static func entry(of state: PathState) -> Entry? {
        guard let outcome = outcome(of: state) else {
            return nil
        }
        guard let current = state.current else {
            return treeEntry(state).map { held in
                Entry(spelling: held.spelling, sha256: nil, disposition: .deleted, marked: state.listedClass == .test)
            }
        }
        return Entry(
            spelling: current.spelling,
            sha256: current.sha256,
            disposition: disposition(of: outcome, in: state),
            marked: state.currentClass == .test && state.selected
        )
    }

    /// Whether the merged results keep the base rows of the path in
    /// `state`: those of a carried path and of a path in neither tree that
    /// the run has no mutant in (one it has a mutant in, it tested).
    static func keepsRows(_ state: PathState) -> Bool {
        let outcome = outcome(of: state)
        return outcome == .carried || (outcome == nil && state.fresh == false)
    }

    /// Whether merged results whose paths are in `states` are complete,
    /// the run having left `results` (nil when it wrote no results file):
    /// when its results are complete, or it wrote none, and no path is
    /// unresolved.
    static func isComplete(_ states: some Sequence<PathState>, results: RunResults?) -> Bool {
        (results?.complete ?? true) && states.allSatisfy { outcome(of: $0) != .unresolved }
    }

    /// `path` in NFC, as the merge compares paths: the standard library's
    /// (`NFC`, decided 2026-12-08), which composes a Hangul syllable
    /// before a final jamo, as Foundation's doesn't. The model shares the
    /// normaliser, which `NFCTests` pins with fixed bytes, and keeps its
    /// own order (`precedes`).
    static func normal(_ path: String) -> String {
        NFC.normalized(path)
    }

    /// Whether `lhs` sorts before `rhs` in NFC: by the UTF-8 bytes of
    /// their NFC spellings.
    static func precedes(_ lhs: String, _ rhs: String) -> Bool {
        Array(normal(lhs).utf8).lexicographicallyPrecedes(Array(normal(rhs).utf8))
    }

    /// What the model knows of each path, by NFC spelling, when the base
    /// lists `files` and holds `rows`, `changes` holds SwiftMutator's
    /// selection, the package's targets are `targets`, and the run left
    /// `results` (nil when it wrote no results file). The new tree is the
    /// results' header's, or `changes`' when there are none (its Swift
    /// files only count). Assumed: no two of the base's entries, and
    /// no two of the tree's, are one path in NFC (the generator draws none;
    /// a tree can't hold both, its keys being `String`s, design §0 B12).
    static func states(
        files: [MutationFile],
        rows: [Mutant],
        changes: MutationChanges,
        targets: [DescribedTarget],
        results: RunResults?
    ) -> [String: PathState] {
        let listed = Dictionary(files.map { (normal($0.path), $0) }) { first, _ in first }
        let swift = (results?.tree ?? changes.tree).filter { $0.key.hasSuffix(swiftSuffix) }
        let entries = swift.map { path, hash in (normal(path), Current(spelling: path, sha256: hash)) }
        let current = Dictionary(entries) { first, _ in first }
        let held = Dictionary(grouping: rows) { normal($0.path) }
        let selected = Set(changes.selection.map(normal))
        let chosen = Set((results?.chosen ?? []).map(normal))
        let fresh = Set((results?.fresh ?? []).map(normal))
        let paths = Set(listed.keys).union(current.keys).union(held.keys)
        return Dictionary(uniqueKeysWithValues: paths.map { path in
            let file = listed[path]
            let state = PathState(
                listed: file.map { Listed(spelling: $0.path, sha256: $0.sha256, disposition: $0.disposition) },
                listedClass: file.map { pathClass($0.path, targets: targets) } ?? .neither,
                rows: held[path]?.count ?? 0,
                hashlessRows: held[path]?.count { $0.fileSHA256 == nil } ?? 0,
                current: current[path],
                currentClass: current[path].map { pathClass($0.spelling, targets: targets) } ?? .neither,
                selected: selected.contains(path),
                chosen: chosen.contains(path),
                fresh: fresh.contains(path),
                ranWithResults: results != nil
            )
            return (path, state)
        })
    }
}

@testable import SwiftStatsCore
import Testing

/// M1's model of the `--since` merge (`MergeModel`), one example per
/// sentence of `MutationMerge.swift`'s header it restates: a path's class
/// from the fixture's targets; deleted paths, marked when they were test
/// paths, and a path in neither tree keeping its rows with no entry; a
/// selected production path unlisted without results, even unchanged; an
/// unchanged production path carried, staying unlisted when the base held
/// it so, and unresolved with a hashless row or when the base held it
/// untested; a changed or new production path unresolved; a path that
/// isn't production untested, carried only when unchanged, with no
/// hashless base row, and the base didn't hold it as production; an entry
/// the base lists deleted not in the base's tree; completeness; and, with a
/// results file, a production path retested when chosen, any path when it
/// holds a fresh result (one that isn't production listed untested), and
/// the selection unlisting nothing.
@Suite("Mutation merge model")
struct MergeModelTests {
    /// A path's state as an example draws it: the base lists it as
    /// `listed` with `listedHash` (nil: lists none), holding `rows` rows
    /// of which `hashless` have no hash, and the new tree holds it with
    /// `current` (nil: lacks), selected, chosen and fresh or not, in a run
    /// with results or without.
    struct Draft {
        /// The path.
        var path: String
        /// The base's disposition; nil when it lists none.
        var listed: MutationFileDisposition? = .tested
        /// The base's hash.
        var listedHash: String? = MergeModelTests.hash
        /// The base's rows.
        var rows = 0
        /// Those with no hash.
        var hashless = 0
        /// The new tree's hash; nil when it lacks the path.
        var current: String? = MergeModelTests.hash
        /// Whether the selection holds it.
        var selected = false
        /// Whether the run chose it.
        var chosen = false
        /// Whether the run has a mutant in it.
        var fresh = false
        /// Whether the run wrote a results file.
        var ranWithResults = false

        /// The state.
        var state: MergeModel.PathState {
            let pathClass = MergeModel.pathClass(path, targets: MappingHarness.mutationTargets)
            return MergeModel.PathState(
                listed: listed.map { MergeModel.Listed(spelling: path, sha256: listedHash, disposition: $0) },
                listedClass: listed == nil ? .neither : pathClass,
                rows: rows,
                hashlessRows: hashless,
                current: current.map { MergeModel.Current(spelling: path, sha256: $0) },
                currentClass: current == nil ? .neither : pathClass,
                selected: selected,
                chosen: chosen,
                fresh: fresh,
                ranWithResults: ranWithResults
            )
        }
    }

    /// A hash.
    static let hash = String(repeating: "1", count: 64)
    /// Another hash.
    static let otherHash = String(repeating: "2", count: 64)

    @Test("""
        a Swift path under a production target's folder is production, under a test target's a test path, and the \
        manifest, a file in no target's folder and a build product are neither
        """)
    func classes() {
        let targets = MappingHarness.mutationTargets
        #expect(MergeModel.pathClass("Sources/Core/Bounds.swift", targets: targets) == .production)
        #expect(MergeModel.pathClass("Sources/Extras/Caff.swift", targets: targets) == .production)
        #expect(MergeModel.pathClass("Tests/ExtrasTests/ScaleTests.swift", targets: targets) == .test)
        #expect(MergeModel.pathClass("Package.swift", targets: targets) == .neither)
        #expect(MergeModel.pathClass("Scripts/Tool.swift", targets: targets) == .neither)
        #expect(MergeModel.pathClass(".build/debug/Generated.swift", targets: targets) == .neither)
        #expect(MergeModel.pathClass("Sources/CoreKit/A.swift", targets: targets) == .neither)
    }

    @Test("""
        a path of the base the new tree lacks is deleted, marked when it is a test path; a path in neither tree has \
        no entry and keeps its rows; an entry the base lists deleted isn't in the base's tree
        """)
    func deletions() {
        let production = Draft(path: "Sources/Core/Bounds.swift", rows: 2, current: nil).state
        let test = Draft(path: "Tests/CoreTests/SignTests.swift", listed: .untested, current: nil).state
        let rowsOnly = Draft(path: "Sources/Core/Gone.swift", listed: nil, rows: 1, current: nil).state
        let listedDeleted = Draft(path: "Sources/Core/Back.swift", listed: .deleted, listedHash: nil).state

        let path = "Sources/Core/Bounds.swift"
        let deleted = MergeModel.Entry(spelling: path, sha256: nil, disposition: .deleted, marked: false)
        #expect(MergeModel.entry(of: production) == deleted)
        #expect(MergeModel.keepsRows(production) == false)
        #expect(MergeModel.entry(of: test)?.marked == true)
        #expect(MergeModel.outcome(of: rowsOnly) == nil && MergeModel.keepsRows(rowsOnly))
        #expect(MergeModel.treeEntry(listedDeleted) == nil)
        #expect(MergeModel.outcome(of: listedDeleted) == .unresolved)
    }

    @Test("""
        a path in neither tree that the run has a mutant in has no entry and keeps none of its base rows, the run \
        having tested it; one it has no mutant in keeps them
        """)
    func freshRowsOnly() throws {
        let path = "Sources/Core/Bounds.swift"
        let fresh = Draft(path: path, listed: nil, rows: 2, current: nil, fresh: true, ranWithResults: true).state
        #expect(MergeModel.outcome(of: fresh) == nil && MergeModel.entry(of: fresh) == nil)
        #expect(MergeModel.keepsRows(fresh) == false)
        let unretested = Draft(path: path, listed: nil, rows: 2, current: nil, ranWithResults: true).state
        #expect(MergeModel.keepsRows(unretested))
        let rows = try MergeBase.shared().rows(of: .bounds)
        let states = MergeModel.states(
            files: [],
            rows: rows,
            changes: MutationChanges(selection: [], tree: [:]),
            targets: MappingHarness.mutationTargets,
            results: .init(chosen: [], fresh: [path], complete: true, tree: [:])
        )
        #expect(states[path].map(MergeModel.keepsRows) == false)
    }

    @Test("""
        without results a selected production path is unlisted, even unchanged; an unchanged production path is \
        carried, stays unlisted when the base held it so, and is unresolved with a hashless row or when the base \
        held it untested; a changed or new production path is unresolved
        """)
    func production() {
        let path = "Sources/Core/Bounds.swift"
        #expect(MergeModel.outcome(of: Draft(path: path, selected: true).state) == .unlisted)
        #expect(MergeModel.outcome(of: Draft(path: path, rows: 2).state) == .carried)
        #expect(MergeModel.entry(of: Draft(path: path, rows: 2).state)?.disposition == .carried)
        #expect(MergeModel.entry(of: Draft(path: path, listed: .unlisted).state)?.disposition == .unlisted)
        #expect(MergeModel.outcome(of: Draft(path: path, rows: 2, hashless: 1).state) == .unresolved)
        #expect(MergeModel.outcome(of: Draft(path: path, listed: .untested).state) == .unresolved)
        #expect(MergeModel.outcome(of: Draft(path: path, current: Self.otherHash).state) == .unresolved)
        #expect(MergeModel.entry(of: Draft(path: path, current: Self.otherHash).state)?.sha256 == Self.otherHash)
        #expect(MergeModel.outcome(of: Draft(path: path, listed: nil).state) == .unresolved)
    }

    @Test("""
        a path that isn't production is untested, carried only when unchanged, with no hashless base row, and the \
        base didn't hold it as production, marked when the selection holds a test path; results are complete \
        exactly when no path is unresolved
        """)
    func otherPaths() {
        let test = "Tests/CoreTests/SignTests.swift"
        #expect(MergeModel.outcome(of: Draft(path: test, listed: .untested).state) == .carried)
        #expect(MergeModel.entry(of: Draft(path: test, listed: .untested).state)?.disposition == .untested)
        #expect(MergeModel.keepsRows(Draft(path: test, listed: .untested, rows: 1).state))
        let hashless = Draft(path: test, listed: .untested, rows: 1, hashless: 1).state
        #expect(MergeModel.outcome(of: hashless) == .untested && MergeModel.keepsRows(hashless) == false)
        #expect(MergeModel.outcome(of: Draft(path: test, listed: .tested).state) == .untested)
        let edited = Draft(path: test, listed: .untested, current: Self.otherHash).state
        #expect(MergeModel.outcome(of: edited) == .untested)
        #expect(MergeModel.entry(of: Draft(path: test, listed: .untested, selected: true).state)?.marked == true)
        let manifest = Draft(path: "Package.swift", listed: .untested, selected: true).state
        #expect(MergeModel.entry(of: manifest)?.marked == false)
        let carried = Draft(path: "Sources/Core/Bounds.swift").state
        let unresolved = Draft(path: "Sources/Core/Signs.swift", current: Self.otherHash).state
        #expect(MergeModel.isComplete([carried], results: nil))
        #expect(MergeModel.isComplete([carried, unresolved], results: nil) == false)
        let incomplete = MergeModel.RunResults(chosen: [], fresh: [], complete: false, tree: [:])
        #expect(MergeModel.isComplete([carried], results: incomplete) == false)
    }

    @Test("""
        with a results file a production path the run chose or has a mutant in is retested, even unchanged, with a \
        hashless row or selected; a path that isn't production is retested only when the run has a mutant in it, \
        listed untested and keeping none of its rows; a selected production path isn't unlisted; incomplete \
        results make the merge incomplete; the new tree is the results'
        """)
    func retested() {
        let path = "Sources/Core/Bounds.swift"
        let test = "Tests/CoreTests/SignTests.swift"
        #expect(MergeModel.outcome(of: Draft(path: path, chosen: true, ranWithResults: true).state) == .retested)
        let fresh = Draft(path: path, fresh: true, ranWithResults: true).state
        #expect(MergeModel.entry(of: fresh)?.disposition == .tested)
        let hashless = Draft(path: path, rows: 2, hashless: 1, fresh: true, ranWithResults: true).state
        #expect(MergeModel.outcome(of: hashless) == .retested && MergeModel.keepsRows(hashless) == false)
        #expect(MergeModel.outcome(of: Draft(path: path, selected: true, chosen: true).state) == .retested)
        #expect(MergeModel.outcome(of: Draft(path: path, selected: true, ranWithResults: true).state) == .carried)
        let edited = Draft(path: path, current: Self.otherHash, selected: true, ranWithResults: true).state
        #expect(MergeModel.outcome(of: edited) == .unresolved)
        let chosenTest = Draft(path: test, listed: .untested, rows: 1, chosen: true, ranWithResults: true).state
        #expect(MergeModel.outcome(of: chosenTest) == .carried && MergeModel.keepsRows(chosenTest))
        let freshTest = Draft(path: test, listed: .untested, rows: 1, fresh: true, ranWithResults: true).state
        #expect(MergeModel.outcome(of: freshTest) == .retested && MergeModel.keepsRows(freshTest) == false)
        #expect(MergeModel.entry(of: freshTest)?.disposition == .untested)
        let carried = Draft(path: path).state
        let complete = MergeModel.RunResults(chosen: [], fresh: [], complete: true, tree: [:])
        #expect(MergeModel.isComplete([carried], results: complete))
        let files = [MutationFile(path: path, sha256: Self.hash, disposition: .tested, changedTest: false, run: 0)]
        let states = MergeModel.states(
            files: files,
            rows: [],
            changes: MutationChanges(selection: [], tree: [path: Self.otherHash]),
            targets: MappingHarness.mutationTargets,
            results: .init(chosen: [], fresh: [], complete: true, tree: [path: Self.hash])
        )
        #expect(states[path]?.current?.sha256 == Self.hash && states[path]?.ranWithResults == true)
    }
}

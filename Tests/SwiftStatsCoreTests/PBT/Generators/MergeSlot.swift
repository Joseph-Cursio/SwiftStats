//
//  MergeSlot.swift
//  SwiftStatsCoreTests
//
//  The paths M1's commands act on (test design §5.2): each file of the
//  Mutation fixture's recorded full run (seven production files holding
//  mutants, four test files, the manifest), `Café.swift`, which the base
//  holds with one mutant and spells decomposed, and six paths the base
//  lacks: a production file in each target (`Caff.swift` sorts before
//  `Café.swift` in NFC and after it by the decomposed bytes, so the files'
//  NFC order can be told from byte order), a test file, a Swift file in no
//  target's folder, a build product, and a file that isn't Swift. Each path
//  lists the commands whose preconditions it meets: what can happen to it
//  in the new tree, what the base can hold of it, and what a run that
//  wrote a results file can record of it.
//

/// A path M1's commands act on.
enum MergeSlot: String, CaseIterable, Sendable {
    /// A production file the base lacks, in `Core`.
    case added
    /// A test file the base lacks.
    case addedTest
    /// `Sources/Core/Bounds.swift`.
    case bounds
    /// `Tests/CoreTests/BoundsTests.swift`.
    case boundsTests
    /// A build product the base lacks.
    case buildProduct
    /// `Café.swift`, which the base spells decomposed.
    case cafe
    /// `Caff.swift`, a production file the base lacks.
    case caff
    /// `Sources/Core/Dormant.swift`.
    case dormant
    /// The package manifest, in no target.
    case manifest
    /// `Sources/Core/NormalizeA.swift`.
    case normalizeA
    /// `Sources/Extras/NormalizeB.swift`.
    case normalizeB
    /// `Tests/CoreTests/NormalizeTests.swift`.
    case normalizeTests
    /// A file the base lacks that isn't Swift.
    case notes
    /// A Swift file the base lacks, in no target's folder.
    case outside
    /// `Sources/Extras/Scale.swift`.
    case scale
    /// `Tests/ExtrasTests/ScaleTests.swift`.
    case scaleTests
    /// `Sources/Core/Signs.swift`.
    case signs
    /// `Tests/CoreTests/SignTests.swift`.
    case signTests
    /// `Sources/Extras/Unused.swift`.
    case unused

    /// What can happen to a path in the new tree.
    enum TreeCommand: String, CaseIterable, Sendable {
        /// The new tree gains the path the base lacks.
        case add
        /// A case-only rename: the new tree spells the file name in lower
        /// case, with the same bytes.
        case caseRename
        /// The new tree lacks the path.
        case delete
        /// The new tree holds the path with another hash.
        case edit
        /// The new tree spells the path precomposed, with the same bytes.
        case respell
        /// Neither tree holds the path, but the base keeps its rows (a
        /// mutant SwiftMutator dropped by design outside the listing).
        case rowsOnly
    }

    /// What the base can hold of a path.
    enum HeldCommand: String, CaseIterable, Sendable {
        /// The base lists the path it otherwise lacks as deleted, with no
        /// hash.
        case heldDeleted
        /// The base held the test or other path untested, as it does, but
        /// with one row of its hash. A full run leaves no row there, yet
        /// the header carries an unchanged path's rows whatever its class,
        /// so a run choosing the path shows whether choosing retests only
        /// production paths.
        case heldRows
        /// The base held the production path unlisted, with no rows.
        case heldUnlisted
        /// The path moved between production and the other classes since
        /// the base: the base held a production path untested (with its
        /// rows), or a test or other path tested by its run, with one row.
        case reclass
        /// One of the path's base rows lost its file hash.
        case stripHash
    }

    /// What a run that wrote a results file can record of a path.
    enum ResultCommand: String, CaseIterable, Sendable {
        /// The run chose the path (its header's `since.files`) and has no
        /// mutant in it.
        case choose
        /// A mutant line for one of the path's keys.
        case retest
        /// One of the path's keys among the header's not-covered mutants,
        /// with no line.
        case retestUncovered
    }

    /// `Café.swift` as the base spells it: `e` and a combining acute accent.
    static let decomposedCafe = "Sources/Extras/Cafe\u{301}.swift"
    /// `Café.swift` precomposed, as a respelling spells it.
    static let precomposedCafe = "Sources/Extras/Caf\u{E9}.swift"
    /// The paths the base lacks.
    static let fresh: Set<Self> = [.added, .addedTest, .buildProduct, .caff, .notes, .outside]

    /// The path as the base spells it, or as `add` spells it.
    var path: String {
        switch self {
        case .added:
            "Sources/Core/Added.swift"

        case .addedTest:
            "Tests/CoreTests/AddedTests.swift"

        case .bounds:
            "Sources/Core/Bounds.swift"

        case .boundsTests:
            "Tests/CoreTests/BoundsTests.swift"

        case .buildProduct:
            ".build/debug/Generated.swift"

        case .cafe:
            Self.decomposedCafe

        case .caff:
            "Sources/Extras/Caff.swift"

        case .dormant:
            "Sources/Core/Dormant.swift"

        case .manifest:
            "Package.swift"

        case .normalizeA:
            "Sources/Core/NormalizeA.swift"

        case .normalizeB:
            "Sources/Extras/NormalizeB.swift"

        case .normalizeTests:
            "Tests/CoreTests/NormalizeTests.swift"

        case .notes:
            "Docs/Notes.md"

        case .outside:
            "Scripts/Tool.swift"

        case .scale:
            "Sources/Extras/Scale.swift"

        case .scaleTests:
            "Tests/ExtrasTests/ScaleTests.swift"

        case .signTests:
            "Tests/CoreTests/SignTests.swift"

        case .signs:
            "Sources/Core/Signs.swift"

        case .unused:
            "Sources/Extras/Unused.swift"
        }
    }

    /// Whether the base's tree holds the path.
    var isHeld: Bool {
        Self.fresh.contains(self) == false
    }

    /// The path with its file name in lower case, as a case-only rename
    /// spells it.
    var caseRenamed: String {
        let parts = path.split(separator: "/", omittingEmptySubsequences: false)
        return (parts.dropLast() + [Substring(parts.last?.lowercased() ?? "")]).joined(separator: "/")
    }

    /// The commands of the new tree whose preconditions the path meets: a
    /// path the base lacks can only be added; a base path can be edited or
    /// deleted, renamed in case when its name is ASCII, respelled when it
    /// isn't, and held as rows only when the base holds rows for it.
    var treeCommands: [TreeCommand] {
        switch self {
        case .added, .addedTest, .buildProduct, .caff, .notes, .outside:
            [.add]

        case .cafe:
            [.edit, .delete, .respell, .rowsOnly]

        case .bounds, .dormant, .normalizeA, .normalizeB, .scale, .signs, .unused:
            [.edit, .delete, .caseRename, .rowsOnly]

        case .boundsTests, .normalizeTests, .scaleTests, .signTests:
            [.edit, .delete, .caseRename]

        case .manifest:
            [.edit, .delete]
        }
    }

    /// Whether the path is under a production target's folder.
    var isProduction: Bool {
        MergeModel.pathClass(path, targets: MappingHarness.mutationTargets) == .production
    }

    /// The commands of the base whose preconditions the path meets: a Swift
    /// path the base lacks can be listed deleted; a production path with
    /// rows can lose a row's hash, be held unlisted or be reclassed; any
    /// other base path can be reclassed or held with a row. Assumed: only a
    /// production path's row loses its hash. A path that isn't production,
    /// unchanged, held untested, with a hashless row keeps none of its rows
    /// (`MutationMerge`'s header as amended on 2026-12-02, and
    /// `MergeModel`, whose examples pin it, as
    /// `MutationMergePBT.hashlessTestRowDropped` pins the merge); no base a
    /// full run leaves holds rows there, so the rows `heldRows` gives such
    /// a path keep their hash.
    var heldCommands: [HeldCommand] {
        switch self {
        case .added, .addedTest, .buildProduct, .caff, .outside:
            [.heldDeleted]

        case .notes:
            []

        case .bounds, .cafe, .dormant, .normalizeA, .normalizeB, .scale, .signs, .unused:
            [.stripHash, .heldUnlisted, .reclass]

        case .boundsTests, .manifest, .normalizeTests, .scaleTests, .signTests:
            [.reclass, .heldRows]
        }
    }

    /// The path as a run's results spell it when the new tree holds it
    /// after `command`: renamed in case after a case-only rename, and
    /// `Café.swift` always precomposed, so it matches a decomposed tree in
    /// NFC only (as the selection spells it).
    func resultSpelling(after command: TreeCommand?) -> String {
        if self == .cafe {
            return Self.precomposedCafe
        }
        return command == .caseRename ? caseRenamed : path
    }

    /// The commands of a run that wrote a results file whose preconditions
    /// the path meets after the tree command `command`: a production path
    /// held as rows only can be retested by a mutant line (of no file hash,
    /// the tree lacking it) or a not-covered mutant, a mutant SwiftMutator
    /// reports outside its listing (`MutationMerge+Paths.isRowsOnly`);
    /// otherwise none when the new tree lacks it (deleted, held as rows
    /// only, or a path the base lacks that isn't added) or it isn't Swift;
    /// a production path can be retested by a mutant line or a not-covered
    /// mutant, or chosen alone; any other Swift path can only be chosen (a
    /// `--since` run chooses test files too, `MutationSince`). Assumed: a
    /// fresh result only on a production path. SwiftMutator mutates
    /// production files, and its mutants elsewhere are dropped by design; a
    /// fresh result on another path retests it, listed untested
    /// (`MutationMerge`'s header as amended on 2026-12-02, and
    /// `MergeModel`, whose examples pin it, as
    /// `MutationMergePBT.freshTestPathRetested` pins the merge), which no
    /// full run gives.
    func resultCommands(after command: TreeCommand?) -> [ResultCommand] {
        if command == .rowsOnly, isProduction {
            return [.retest, .retestUncovered]
        }
        let inTree = isHeld ? command != .delete && command != .rowsOnly : command == .add
        guard inTree, path.hasSuffix(MergeModel.swiftSuffix) else {
            return []
        }
        return isProduction ? [.retest, .retestUncovered, .choose] : [.choose]
    }
}

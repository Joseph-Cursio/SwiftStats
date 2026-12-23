//
//  RiskyUntestedTests+Expected.swift
//  SwiftStatsCoreTests
//
//  What risky + untested says of the `Risky` fixture (PRD §8), worked out
//  by hand from its sources and its recorded coverage.
//

@testable import SwiftStatsCore

extension RiskyUntestedTests {
    /// Every production marker's verdict, sorted.
    static let expectedVerdicts = [
        // Case 1: a function no test bundle links, an inactive #if branch.
        "Sources/Orphan/Orphan.swift:3 forceUnwrap: no data: in a function with no coverage data",
        "\(RiskyFixture.crash):10 forceUnwrap: untested",
        // Case 3: a partly run line, whose `else` body didn't run.
        "\(RiskyFixture.crash):16 forceUnwrap: untested",
        "\(RiskyFixture.crash):23 forceUnwrap: untested",
        // Case 4: an unmapped signature line in a function that ran nothing.
        "\(RiskyFixture.crash):31 implicitlyUnwrappedOptional: untested",
        // Case 5: the same in a function that ran.
        "\(RiskyFixture.crash):39 implicitlyUnwrappedOptional: "
            + "no data: on a line with no code region in a function that ran",
        "\(RiskyFixture.crash):47 forceUnwrap: no data: in an inactive #if branch",
        "\(RiskyFixture.crash):5 forceUnwrap: tested",
        // Case 3's override: the nested function ran nothing, though
        // its one line carries the outer function's count.
        "\(RiskyFixture.crash):56 forceUnwrap: untested",
        // Two findings on one line, without columns, are two markers.
        "\(RiskyFixture.crash):62 forceUnwrap: tested",
        "\(RiskyFixture.crash):62 forceUnwrap: tested",
        // Two untested markers in one function.
        "\(RiskyFixture.crash):72 forceUnwrap: untested",
        "\(RiskyFixture.crash):73 forceUnwrap: untested",
        // A tested and an untested marker in one function.
        "\(RiskyFixture.crash):79 forceUnwrap: tested",
        "\(RiskyFixture.crash):81 forceUnwrap: untested",
        "\(RiskyFixture.crash):88 forceCast: tested",
        // Globals hold no code region, so their file has no line data.
        "\(RiskyFixture.globals):2 nonisolatedUnsafe: no data: in a file with no coverage data",
        "\(RiskyFixture.globals):5 forceTry: no data: in a file with no coverage data",
        // Case 3 on lines that ran in part: one side of `?:` each, the
        // right side of `??`, a cast, and two rules on one line.
        "\(RiskyFixture.parts):11 forceUnwrap: tested",
        "\(RiskyFixture.parts):11 forceUnwrap: untested",
        "\(RiskyFixture.parts):16 forceUnwrap: untested",
        "\(RiskyFixture.parts):21 forceCast: untested",
        "\(RiskyFixture.parts):26 forceTry: untested",
        "\(RiskyFixture.parts):26 forceUnwrap: tested",
        // A later condition has no region of its own.
        "\(RiskyFixture.parts):32 forceUnwrap: tested, partly run",
        // A closure that ran for no element.
        "\(RiskyFixture.parts):38 forceUnwrap: untested",
        "\(RiskyFixture.parts):6 forceUnwrap: untested",
        // Case 2: `work` ran; only the initialiser ran; nothing ran; no code.
        "\(RiskyFixture.race):16 uncheckedSendable: untested",
        "\(RiskyFixture.race):2 uncheckedSendable: tested",
        "\(RiskyFixture.race):30 uncheckedSendable: untested",
        "\(RiskyFixture.race):41 uncheckedSendable: no data: on a type with no coverage data",
        "\(RiskyFixture.race):46 nonisolatedUnsafe: tested",
        // A stored property without an initialiser holds no region.
        "\(RiskyFixture.race):57 implicitlyUnwrappedOptional: no data: on a line with no code region outside functions",
        // A stored-property initialiser the tests ran, and one they didn't.
        "\(RiskyFixture.race):59 forceTry: tested",
        "\(RiskyFixture.race):76 forceTry: untested",
        // Case 2: a type whose only code is an initial value, which ran.
        "\(RiskyFixture.race):90 uncheckedSendable: tested",
        // Case 2: only the initialiser and the deinitialiser ran, as
        // building and releasing an instance runs them.
        "\(RiskyFixture.race):97 uncheckedSendable: untested",
        // Case 2: a lazy getter that didn't run and one that did; only
        // an initialiser, which ran; only an initial value, which didn't.
        "\(RiskyFixture.uses):11 uncheckedSendable: untested",
        "\(RiskyFixture.uses):2 uncheckedSendable: tested",
        "\(RiskyFixture.uses):20 uncheckedSendable: tested",
        "\(RiskyFixture.uses):31 uncheckedSendable: untested"
    ]

    /// The signal's rows.
    static let expectedRows = [
        "| # | Function, type or file | Score | Untested by rule | Unsure | Lines | Regions | Member |",
        "| --- | --- | --- | --- | --- | --- | --- | --- |",
        // Two untested markers score 2, listed first though other
        // subjects' regions are as low.
        "| 1 | `Crash::static func twice(_: Int?, _: Int?) -> Int` (Sources/Risky/Crash.swift:71) | 2 | "
            + "forceUnwrap 2/2 | 0 | 0/4 (0%) | 0/1 (0%) | yes |",
        "| 2 | `Crash::static func neverRun(_: Int?) -> Int` (Sources/Risky/Crash.swift:9) | 1 | forceUnwrap "
            + "1/1 | 0 | 0/3 (0%) | 0/1 (0%) | yes |",
        "| 3 | `Crash::static func neverRunSignature(_: Int!) -> Int` (Sources/Risky/Crash.swift:30) | 1 | "
            + "implicitlyUnwrappedOptional 1/1 | 0 | 0/3 (0%) | 0/1 (0%) | yes |",
        "| 4 | `Crash::static func outer(_: Int?) -> Int / func inner(_: Int?) -> Int` "
            + "(Sources/Risky/Crash.swift:56) | 1 | forceUnwrap 1/1 | 0 | 0/1 (0%) | 0/1 (0%) | yes |",
        "| 5 | `UnbuiltHolder` (Sources/Risky/Uses.swift:31) | 1 | uncheckedSendable 1/1 | 0 | 0/1 (0%) | 0/1 "
            + "(0%) | yes |",
        "| 6 | `UnbuiltSettings` (Sources/Risky/Race.swift:76) | 1 | forceTry 1/1 | 0 | 0/2 (0%) | 0/2 (0%) | "
            + "yes |",
        "| 7 | `Untouched` (Sources/Risky/Race.swift:30) | 1 | uncheckedSendable 1/1 | 0 | 0/4 (0%) | 0/2 "
            + "(0%) | yes |",
        // A line that ran, whose unwrap is in code that didn't: the
        // function's lines all ran, its regions didn't.
        "| 8 | `Parts::static func fallback(_: Int?, _: Int?) -> Int` (Sources/Risky/Parts.swift:15) | 1 | "
            + "forceUnwrap 1/1 | 0 | 3/3 (100%) | 1/2 (50%) | yes |",
        "| 9 | `Parts::static func total(_: [Int?]) -> Int` (Sources/Risky/Parts.swift:37) | 1 | forceUnwrap "
            + "1/1 | 0 | 3/3 (100%) | 1/2 (50%) | yes |",
        "| 10 | `UnreadCache` (Sources/Risky/Uses.swift:11) | 1 | uncheckedSendable 1/1 | 0 | 1/2 (50%) | 1/2 "
            + "(50%) | yes |",
        // The `try!` never ran, the unwrap beside it did.
        "| 11 | `Parts::static func parsed(_: String?, _: Int?) -> Int` (Sources/Risky/Parts.swift:25) | 1 | "
            + "forceTry 1/1, forceUnwrap 0/1 | 0 | 3/3 (100%) | 3/5 (60%) | yes |",
        "| 12 | `Crash::static func fallback(_: Int?, _: Int?) -> Int` (Sources/Risky/Crash.swift:15) | 1 | "
            + "forceUnwrap 1/1 | 0 | 4/4 (100%) | 2/3 (66.67%) | yes |",
        "| 13 | `OnlyBuilt` (Sources/Risky/Race.swift:16) | 1 | uncheckedSendable 1/1 | 0 | 2/5 (40%) | 2/3 "
            + "(66.67%) | yes |",
        "| 14 | `Parts::static func cast(_: Any?) -> Int` (Sources/Risky/Parts.swift:20) | 1 | forceCast 1/1 "
            + "| 0 | 3/3 (100%) | 2/3 (66.67%) | yes |",
        // One untested marker of two scores 1: untested, then all.
        "| 15 | `Parts::static func either(_: Int?, _: Int?, _: Bool) -> Int` (Sources/Risky/Parts.swift:10) "
            + "| 1 | forceUnwrap 1/2 | 0 | 3/3 (100%) | 2/3 (66.67%) | yes |",
        "| 16 | `Parts::static func firstElement(_: [Int]?) -> Int` (Sources/Risky/Parts.swift:5) | 1 | "
            + "forceUnwrap 1/1 | 0 | 3/3 (100%) | 2/3 (66.67%) | yes |",
        "| 17 | `Crash::static func branch(_: Int?, _: Bool) -> Int` (Sources/Risky/Crash.swift:21) | 1 | "
            + "forceUnwrap 1/1 | 0 | 5/6 (83.33%) | 3/4 (75%) | yes |",
        "| 18 | `Crash::static func mixed(_: Int?, _: Bool) -> Int` (Sources/Risky/Crash.swift:78) | 1 | "
            + "forceUnwrap 1/2 | 0 | 6/7 (85.71%) | 3/4 (75%) | yes |",
        "| 19 | `Released` (Sources/Risky/Race.swift:97) | 1 | uncheckedSendable 1/1 | 0 | 5/8 (62.50%) | 3/4 "
            + "(75%) | yes |"
    ]
}

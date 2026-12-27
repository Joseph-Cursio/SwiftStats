//
//  CrossCheckWorldGen.swift
//  SwiftStatsCoreTests
//
//  Worlds for the cross-check's planted causes (M7b PBT round 2): a
//  consistent package, both sides' facts derived from it, and none, one or
//  two of `CrossCheckCauses`' entries of one family group planted in it. The
//  world says which items the cross-check must give; nothing here calls it.
//
//  `+World` builds the package, `+Locals` its local types and the other
//  declarations that stand close together, `+Causes` draws the causes,
//  `+Sites` lists where one can go, and `+Bounds` says which of those places
//  a scan could show it at. `+Labels` names what a draw holds.
//
//  The shares are the design's: no cause in 0.25 of the draws, one in 0.45,
//  two on different items in 0.15 and two on one item in 0.15.
//
//  Every draw is built from arrays, in the order they were filled, so a
//  seed gives one world in every process.
//
//  A few facts are made up, where a scan would give others that the items
//  don't depend on. The first place of a syntax edge is line 1 of a file named
//  after its source (`CrossCheckWorld.edge`). That of M7's row is a line that
//  counts the rows, in such a file, in the source's extension's when the code
//  is another target's, or in `Free.swift` for a container's. Every type of a
//  target has its lines from 1 up in blocks of 100. The entries that a scan
//  shouldn't give, or can't, are named in `+Bounds`.
//

import PropertyBased
@testable import SwiftStatsCore

/// Generators of worlds with planted causes.
enum CrossCheckWorldGen {
    /// The runs of a property over cycles: at least what design D14 asks for,
    /// with the margin of one and a half, for the entry whose kind is shown
    /// least often. So a property should require an entry's own label, not
    /// `hiddenLabel(_:)`.
    static let cycleRuns = 440
    /// The runs of one over edges and referrers. Its group has 47
    /// entries, so each is rare.
    static let edgeRuns = 1_590
    /// The runs of one over local types.
    static let localRuns = 670
    /// The runs of one over module pairs, values and test targets.
    static let moduleRuns = 590
    /// The shares of the draws, in hundredths: a number below `noCause` is
    /// no cause, one below `oneCause` one, one below `twoApart` two on
    /// different items, and any other two on one item.
    private static let noCause = 25
    private static let oneCause = 70
    private static let twoApart = 85
    private static let hundred = 100
    /// The largest number that picks from a list. Assumed: far more than any
    /// list holds, so that taking it modulo the list's count favours none.
    private static let largestPick = 99_999
    /// How many types the first path goes through.
    static let pathLengths = 3...4
    /// How many imports of other packages' modules are drawn; some repeat.
    private static let outsideCounts = 0...3
    /// How many of the base's types are idle: enough for two causes that
    /// each need two.
    static let idleCounts = 4...6
    /// How many types are nested in `Outer`: enough for two of one family
    /// after a cause took one.
    static let nestedCounts = 3...4
    /// How many twins, grouped types and local types there are.
    static let crowdCounts = 0...2

    /// How a function is named, as often as it stands here: by a USR its local
    /// types' begin with five times in eight, its own or its accessor's.
    private static let namings: [FunctionNaming] = [
        .usr, .usr, .usr, .accessor, .accessor, .objectiveC, .absent, .absent
    ]
    /// How many functions of a world are named so before the list starts
    /// again. Hardly any world has more.
    static let namingCount = 6
    /// A number that picks from a list, shrinking toward its first.
    private static let pick = Gen<Int>.value(in: 0...largestPick)

    /// The targets and imports.
    private static let packages = zip(
        Pick.element(of: CrossCheckWorldDraft.Shape.allCases),
        pick,
        pick,
        pick.array(of: outsideCounts),
        pick
    )
    .map { shape, order, tested, outside, quiet in
        CrossCheckWorldDraft.Package(
            shape: shape,
            order: order,
            tested: tested,
            outside: outside,
            quiet: quiet
        )
    }

    /// The base target's types.
    private static let bases = zip(
        Gen<Int>.value(in: idleCounts),
        pick,
        Gen<Int>.value(in: nestedCounts),
        Gen<Int>.value(in: pathLengths),
        Gen.bool(),
        Pick.element(of: CrossCheckWorldDraft.Loop.allCases)
    )
    .map { idleCount, firstIdle, nestedCount, pathLength, isPathNested, loop in
        CrossCheckWorldDraft.Base(
            idleCount: idleCount,
            firstIdle: firstIdle,
            nestedCount: nestedCount,
            pathLength: pathLength,
            isPathNested: isPathNested,
            loop: loop
        )
    }

    /// What stands close together.
    private static let crowds = zip(
        Gen<Int>.value(in: crowdCounts),
        Gen<Int>.value(in: crowdCounts),
        Pick.element(of: CrossCheckWorldDraft.Line.allCases),
        Gen.bool(),
        Gen.bool(),
        Gen<Int>.value(in: crowdCounts),
        Pick.element(of: namings).array(of: namingCount...namingCount)
    )
    .map { twins, grouped, line, hasHidden, hasGuarded, locals, namings in
        CrossCheckWorldDraft.Crowd(
            twins: twins,
            grouped: grouped,
            line: line,
            hasHidden: hasHidden,
            hasGuarded: hasGuarded,
            locals: locals,
            namings: namings
        )
    }

    /// The causes.
    private static let causes = zip(
        Gen<Int>.value(in: 0..<hundred).map(shape),
        pick,
        pick,
        pick,
        pick,
        Gen.bool(),
        Gen.bool()
    )
    .map { shape, first, second, firstSite, secondSite, changesSource, prefersTargets in
        CrossCheckCauseDraft(
            shape: shape,
            first: first,
            second: second,
            firstSite: firstSite,
            secondSite: secondSite,
            changesSource: changesSource,
            prefersTargets: prefersTargets
        )
    }

    /// The decisions behind a world and its causes.
    private static let drafts = zip(packages, bases, crowds, causes).map { package, base, crowd, chosen in
        (CrossCheckWorldDraft(package: package, base: base, crowd: crowd), chosen)
    }

    /// Worlds with causes of family group (c). A draw whose causes have no
    /// place in its world is dropped, here and in the other groups; the
    /// census checks that none is.
    static let cycleCases = drafts.compactMap { draft, chosen in
        planting(chosen, of: .cycles, in: draft).map { CrossCheckCycleCase(planting: $0) }
    }
    /// Worlds with causes of family group (b).
    static let edgeCases = drafts.compactMap { draft, chosen in
        planting(chosen, of: .edges, in: draft).map { CrossCheckEdgeCase(planting: $0) }
    }
    /// Worlds with causes of family group (d).
    static let localCases = drafts.compactMap { draft, chosen in
        planting(chosen, of: .locals, in: draft).map { CrossCheckLocalCase(planting: $0) }
    }
    /// Worlds with causes of family group (a).
    static let moduleCases = drafts.compactMap { draft, chosen in
        planting(chosen, of: .modules, in: draft).map { CrossCheckModuleCase(planting: $0) }
    }

    /// The shape at `share` hundredths of the draws.
    private static func shape(at share: Int) -> CrossCheckCauseDraft.Shape {
        if share < noCause {
            return .absent
        }
        if share < oneCause {
            return .one
        }
        return share < twoApart ? .apart : .together
    }
}

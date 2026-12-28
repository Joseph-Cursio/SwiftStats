//
//  CrossCheckWorldGenTests+Worlds.swift
//  SwiftStatsCoreTests
//
//  The plainest and the fullest world `CrossCheckWorldGen` builds, written
//  out, and what every drawn world's facts have in common with a scan's.
//

@testable import SwiftStatsCore
import Testing

extension CrossCheckWorldGenTests {
    /// The last order of three targets: the reverse of how they are listed.
    private static let reversed = 5
    /// The number that has the test target import every other.
    private static let everyLayer = 6
    /// The number of the import `CoreTests > Numerics`.
    private static let testImport = 7
    /// How far on in the pool the fullest world's idle names start.
    private static let idleStart = 2
    /// Every decision at its least.
    private static let plainest = CrossCheckWorldDraft(
        package: CrossCheckWorldDraft.Package(
            shape: .pair, order: 0, tested: 0, outside: [], quiet: 0
        ),
        base: CrossCheckWorldDraft.Base(
            idleCount: CrossCheckWorldGen.idleCounts.lowerBound,
            firstIdle: 0,
            nestedCount: CrossCheckWorldGen.nestedCounts.lowerBound,
            pathLength: CrossCheckWorldGen.pathLengths.lowerBound,
            isPathNested: false,
            loop: .absent
        ),
        crowd: CrossCheckWorldDraft.Crowd(
            twins: 0, grouped: 0, line: .absent, hasHidden: false, hasGuarded: false, locals: 0, namings: []
        )
    )
    /// Every part there is, the most of each, and names that start two on.
    private static let fullest = CrossCheckWorldDraft(
        package: CrossCheckWorldDraft.Package(
            shape: .chain,
            order: reversed,
            tested: everyLayer,
            outside: [0, testImport],
            quiet: (1 << CrossCheckWorldGen.Quiet.allCases.count) - 1
        ),
        base: CrossCheckWorldDraft.Base(
            idleCount: CrossCheckWorldGen.idleCounts.upperBound,
            firstIdle: idleStart,
            nestedCount: CrossCheckWorldGen.nestedCounts.upperBound,
            pathLength: CrossCheckWorldGen.pathLengths.upperBound,
            isPathNested: true,
            loop: .joined
        ),
        crowd: CrossCheckWorldDraft.Crowd(
            twins: CrossCheckWorldGen.crowdCounts.upperBound,
            grouped: CrossCheckWorldGen.crowdCounts.upperBound,
            line: .two,
            hasHidden: true,
            hasGuarded: true,
            locals: CrossCheckWorldGen.crowdCounts.upperBound,
            namings: [.accessor, .absent]
        )
    )

    /// The labels of `world`'s syntax types, in order.
    private static func types(_ world: CrossCheckWorld) -> [String] {
        world.syntaxTypes.map { world.label(of: $0.identity) }
    }

    /// The edges of `world`'s syntax side, in order.
    private static func edges(_ world: CrossCheckWorld) -> [String] {
        world.syntaxEdges.map { "\(world.label(of: $0.source)) > \(world.label(of: $0.target))" }
    }

    /// The imports of `world`'s syntax side, in order.
    private static func imports(_ world: CrossCheckWorld) -> [String] {
        world.imports.map { "\($0.fromModule) > \($0.toModule)" }
    }

    /// Whether `first` and `second` don't meet, or one lies in the other and
    /// is smaller.
    private static func areApart(_ first: SourceSpan, _ second: SourceSpan) -> Bool {
        if first.end < second.start || second.end < first.start {
            return true
        }
        return first != second && (first.contains(second) || second.contains(first))
    }

    /// The plainest world.
    @Test("the plainest world is built as written out")
    func plainestWorldIsBuilt() {
        let world = CrossCheckWorldGen.world(Self.plainest)
        #expect(world.targets.map(\.name) == ["Core", "Ext", "CoreTests", "Gen"])
        #expect(Self.types(world) == [
            "Core/Alpha", "Core/Beta", "Core/Gamma", "Core/East", "Core/West", "Core/North",
            "Core/Desk", "Core/Lamp", "Core/Shelf", "Core/Chair",
            "Core/Outer", "Core/Outer.Left", "Core/Outer.Right", "Core/Outer.Top",
            "Ext/Cup", "Ext/Dish", "Ext/Fork", "Ext/Bowl",
            "Gen/Tool", "Gen/Kit", "Gen/Gear", "CoreTests/DeskTests"
        ])
        #expect(Self.edges(world) == [
            "Core/Alpha > Core/Beta", "Core/Beta > Core/Gamma", "Core/East > Core/West", "Core/West > Core/North",
            "Ext/Fork > Ext/Bowl"
        ])
        #expect(Self.imports(world) == ["Ext > Core", "CoreTests > Core"])
        #expect(world.items.isEmpty)
        #expect(world.agreements == [.modulePairs: 2, .moduleValues: 20, .edges: 5, .referrers: 5, .cycles: 0])
        #expect(world.excluded == [0, 0])
    }

    /// The fullest world.
    @Test("the fullest world is built as written out")
    func fullestWorldIsBuilt() {
        let world = CrossCheckWorldGen.world(Self.fullest)
        #expect(world.targets.map(\.name) == ["Core", "Ext", "App", "CoreTests", "Gen"])
        #expect(Self.types(world) == [
            "App/Hub", "App/Alpha", "App/Hub.Rim", "App/Gamma", "App/Delta",
            "App/East", "App/West", "App/North", "App/Day", "App/Night",
            "App/Shelf", "App/Chair", "App/Stool", "App/Bench", "App/Desk", "App/Lamp",
            "App/Outer", "App/Outer.Left", "App/Outer.Right", "App/Outer.Top", "App/Outer.Base",
            "Ext/Cup", "Ext/Dish", "Ext/Fork", "Ext/Bowl", "Ext/Alpha", "Ext/Shelf",
            "Core/Crate", "Core/Barrel", "Core/Chest", "Core/Trunk", "Core/Alpha", "Core/Shelf",
            "Gen/Tool", "Gen/Kit", "Gen/Gear", "CoreTests/DeskTests",
            "Ext/Outer+", "Ext/Outer.Seal", "Ext/Outer.Stamp",
            "App/Cog", "App/Cam", "App/Slip@Sources/App/Shelf.swift",
            "App/Step in App::Alpha.func make0()", "App/Step in App::func start1()"
        ])
        #expect(Self.edges(world) == [
            "App/Day > App/Night", "App/Night > App/Day",
            "App/Alpha > App/Hub.Rim", "App/Hub.Rim > App/Gamma", "App/Gamma > App/Delta", "App/Delta > App/Day",
            "App/East > App/West", "App/West > App/North",
            "Ext/Fork > Ext/Bowl", "Ext/Alpha > Ext/Fork", "Core/Chest > Core/Trunk", "Core/Alpha > Core/Chest",
            "Ext/Outer.Seal > Ext/Fork"
        ])
        #expect(Self.imports(world) == [
            "Ext > App", "Core > App", "Core > Ext", "CoreTests > App", "CoreTests > Ext", "CoreTests > Core",
            "App > Logging", "CoreTests > Numerics", "Ext > Ext", "App > Swift", "App > CShim"
        ])
        #expect(world.items.isEmpty)
        #expect(world.agreements == [.modulePairs: 9, .moduleValues: 25, .edges: 13, .referrers: 13, .cycles: 1])
        #expect(world.excluded == [1, 1])
    }

    /// Each syntax type has a record of its name, with its module's before it
    /// in an extension spelled so, where it says it is declared, each USR is
    /// one type's, and two records of a file are apart or one in the other,
    /// never one place.
    @Test("each type lies where it says it is declared", arguments: CrossCheckCause.Group.allCases)
    func typesLieWhereTheyAreDeclared(_ group: CrossCheckCause.Group) throws {
        for planting in try Self.census(group) {
            let world = planting.world
            #expect(world.syntaxTypes.allSatisfy { type in
                let path = type.identity.typePath
                return world.records.contains { record in
                    record.module == type.identity.module && [path, "\(record.module).\(path)"].contains(record.name)
                        && record.file == type.file && record.range.start.line == type.line
                        && record.isExtension == (type.identity.kindClass == .group)
                        && record.isLocal == (type.identity.localTo.isEmpty == false)
                }
            }, "\(planting.causes)")
            #expect(Set(world.indexNodes.map(\.usr)).count == world.indexNodes.count, "\(planting.causes)")
            for (place, first) in world.records.enumerated() {
                #expect(world.records.dropFirst(place + 1).allSatisfy { second in
                    first.file != second.file || Self.areApart(first.range, second.range)
                }, "\(planting.causes)")
            }
        }
    }

    /// No target imports itself through others, and code names only what it
    /// can see: a private type from its own file, and another target's type
    /// where the target imports it.
    @Test("code names only what it can see", arguments: CrossCheckCause.Group.allCases)
    func codeNamesWhatItCanSee(_ group: CrossCheckCause.Group) throws {
        for planting in try Self.census(group) {
            let world = planting.world
            let pairs = world.syntaxPairs.union(world.indexPairs)
            let names = world.targets.map(\.name)
            #expect(names.allSatisfy { CrossCheckWorld.reach($0, pairs).contains($0) == false }, "\(planting.causes)")
            let labels = world.labelsByUSR
            let indexEdges = world.indexLinks.compactMap { link in
                link.source.flatMap { labels[$0] }.map { [$0, labels[link.target] ?? ""] }
            }
            let syntaxEdges = world.syntaxEdges.map { [$0.source, $0.target].map(world.label(of:)) }
            for edge in indexEdges + syntaxEdges {
                let files = edge.map { world.record(of: $0)?.file ?? CrossCheckWorld.file(of: $0) }
                #expect(CrossCheckWorld.typeFile(of: edge[1]).isEmpty || files[0] == files[1], "\(planting.causes)")
                let modules = edge.map(CrossCheckWorld.module)
                let ways = [modules, modules.reversed()].map { CrossCheckWorld.Arrow(source: $0[0], target: $0[1]) }
                #expect(modules[0] == modules[1] || ways.contains(where: pairs.contains), "\(planting.causes)")
            }
        }
    }
}

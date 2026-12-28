//
//  CrossCheckCauses+Modules.swift
//  SwiftStatsCoreTests
//
//  Family group (a): module pairs, the module values they feed, and test
//  targets. A pair on one side feeds `ceAll` of its importer, and when it is
//  a target of the scan `cePackage` of the importer, `caDirect` or
//  `caTests` of the target, and both instabilities; `CrossCheckWorld`
//  derives those.
//

@testable import SwiftStatsCore

extension CrossCheckCauses {
    /// Family group (a).
    static let modules = [
        conditionalImport, partlyConditionalImport, pluginImport, systemImport, conditionalSystemImport,
        toolchainImport, reexportedModule, strayImport, strayModuleEdge, unfedValue, halfFedValue, valueBesidePair,
        testTargetEdges
    ]

    /// Every `import` of the module is in an inactive `#if` branch. "Under
    /// an `#if`: SwiftCodeMetrics reads every branch, the index only the
    /// active one."
    static let conditionalImport = pair("conditionalImport", .buildConfiguration, .module) { world, site in
        world.addImport(site.from, site.into)
        world.putImportUnderCondition(site.from, site.into, facts: CrossCheckWorld.referenceCount)
    }

    /// One `import` of the module is under an `#if` and one isn't, and the
    /// index has no edge. The one that is always compiled isn't "under an
    /// `#if`", so "no rule explains it".
    static let partlyConditionalImport = pair("partlyConditionalImport", .unclassified, .alone) { world, site in
        world.addImport(site.from, site.into)
        world.putImportUnderCondition(site.from, site.into, facts: 1)
    }

    /// A plugin target imports a module. "In a plugin target, whose units
    /// the index doesn't read."
    static let pluginImport = CrossCheckCause(
        name: "pluginImport",
        group: .modules,
        place: .pluginPair,
        kind: .pluginTarget,
        role: .pluginModule
    ) { world, site in
        world.addImport(site.from, site.into)
        world.state(.pluginTarget, .modulePairs, .syntax, site.key)
    }

    /// The importer's units depend on the module and mark it a system one.
    /// "An import of a system module, which the index keeps no edge for."
    static let systemImport = pair("systemImport", .systemModule, .module) { world, site in
        world.addImport(site.from, site.into)
        world.systemModules.append(IndexSystemModule(module: site.from, systemModule: site.into))
    }

    /// `#if canImport(Darwin)` around every import of a module the units mark
    /// as a system one. They do, so the branch is the active one that the
    /// index reads, and "under an `#if`" explains nothing: `buildConfiguration`
    /// is for a pair where "`indexSystemModule` holds no row for (from, to)"
    /// (§6.3 row 1; a scan of such a package gives `systemModule`).
    static let conditionalSystemImport = pair("conditionalSystemImport", .systemModule, .alone) { world, site in
        world.addImport(site.from, site.into)
        world.putImportUnderCondition(site.from, site.into, facts: CrossCheckWorld.referenceCount)
        world.systemModules.append(IndexSystemModule(module: site.from, systemModule: site.into))
    }

    /// `#if compiler(>=6)` around every `import SwiftShims`, which the units
    /// don't record. "Such a pair is `systemModule` whether its imports are
    /// conditional or not" (erratum E9).
    static let toolchainImport = CrossCheckCause(
        name: "toolchainImport",
        group: .modules,
        place: .toolchain,
        kind: .systemModule,
        role: .alone
    ) { world, site in
        world.addImport(site.from, site.into)
        world.putImportUnderCondition(site.from, site.into, facts: CrossCheckWorld.referenceCount)
        world.state(.systemModule, .modulePairs, .syntax, site.key)
    }

    /// The importer imports a target that has `@_exported import` of the
    /// module, and no file of its own imports it. "Reached through
    /// `@_exported import`, with no importing file."
    static let reexportedModule = CrossCheckCause(
        name: "reexportedModule",
        group: .modules,
        place: .reexport,
        kind: .reexport,
        role: .alone
    ) { world, site in
        guard let relay = world.relay(from: site.from, to: site.into) else {
            return
        }
        world.exportImport(relay, site.into)
        world.addModuleEdge(site.from, site.into, files: 0)
        world.state(.reexport, .modulePairs, .index, site.key)
    }

    /// An unconditional import of a module that the index neither has an
    /// edge to nor calls a system module: "no rule explains it".
    static let strayImport = pair("strayImport", .unclassified, .alone) { world, site in
        world.addImport(site.from, site.into)
    }

    /// An index edge with an importing file, to a module that nothing
    /// re-exports and no `import` names: "no rule explains it".
    static let strayModuleEdge = CrossCheckCause(
        name: "strayModuleEdge",
        group: .modules,
        place: .pair,
        kind: .unclassified,
        role: .alone
    ) { world, site in
        world.addModuleEdge(site.from, site.into, files: 1)
        world.state(.unclassified, .modulePairs, .index, site.key)
    }

    /// A stored value differs and no pair feeds it. "When no pair feeds the
    /// value [...] the value item is `unclassified`" (§6.3.1).
    static let unfedValue = CrossCheckCause(
        name: "unfedValue",
        group: .modules,
        place: .value,
        kind: .unclassified,
        role: .alone
    ) { world, site in
        world.shift(site.into, of: site.from)
    }

    /// `ceAll` differs by two and one conditional import feeds it. "Classed
    /// only when the one-sided pair items that feed the value explain the
    /// whole numeric difference" (§6.3.1). The pair keeps its own kind.
    static let halfFedValue = pair("halfFedValue", .buildConfiguration, .alone) { world, site in
        world.addImport(site.from, site.into)
        world.putImportUnderCondition(site.from, site.into, facts: CrossCheckWorld.referenceCount)
        world.shift("ceAll", of: site.from)
    }

    /// `caTests` differs beside a conditional import that feeds only the
    /// importer's outgoing values, so "no pair feeds the value" (§6.3.1).
    static let valueBesidePair = pair("valueBesidePair", .buildConfiguration, .alone) { world, site in
        world.addImport(site.from, site.into)
        world.putImportUnderCondition(site.from, site.into, facts: CrossCheckWorld.referenceCount)
        world.shift("caTests", of: site.from)
    }

    /// Two types of a test target name each other. "A test target's type
    /// edges, outside the index's production scope": one item for the
    /// target, and none for its edges, referrers and cycle (§6.2 3 and 5).
    static let testTargetEdges = CrossCheckCause(
        name: "testTargetEdges",
        group: .modules,
        place: .testTarget,
        kind: .testScope,
        role: .alone
    ) { world, site in
        let suite = world.fresh("Suite", in: site.from)
        world.declare(suite)
        let helper = world.fresh("Helper", in: site.from)
        world.declare(helper)
        world.addSyntaxEdge(suite, helper)
        world.addSyntaxEdge(helper, suite)
        world.state(.testScope, .testModules, .syntax, [site.from])
    }

    /// An entry whose item is the syntax side's pair at its site.
    private static func pair(
        _ name: String,
        _ kind: CrossCheckKind,
        _ role: CrossCheckCause.Role,
        edit: @escaping @Sendable (inout CrossCheckWorld, CrossCheckSite) -> Void
    ) -> CrossCheckCause {
        CrossCheckCause(name: name, group: .modules, place: .pair, kind: kind, role: role) { world, site in
            edit(&world, site)
            world.state(kind, .modulePairs, .syntax, site.key)
        }
    }
}

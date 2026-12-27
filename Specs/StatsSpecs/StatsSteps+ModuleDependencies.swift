import Gherkin
@testable import SwiftStatsCore

/// Module dependencies, from the source and from the index (PRD §6.2, §7.6).
extension StatsSteps {
    /// The columns of `Then the module dependencies are:`.
    enum ModuleColumn: String, CaseIterable {
        /// The module that imports another.
        case module
        /// The other one.
        case dependsOn = "depends on"
        /// Which reading found it.
        case foundIn = "found in"
        /// The difference's kind.
        case why
    }

    /// Defines the step about module dependencies, which the When step about
    /// type dependencies finds too.
    static func defineModuleDependencySteps(in registry: inout StepRegistry<StatsWorld>) throws {
        try registry.define("the module dependencies are:") { world, context in
            let table = try context.dataTable()
            let columns = try checkedColumns(of: table, as: ModuleColumn.self)
            let actual = try world.require(world.typeDependencies).modules.map { dependency in
                columns.map { column in
                    switch column {
                    case .module:
                        dependency.module

                    case .dependsOn:
                        dependency.target

                    case .foundIn:
                        dependency.foundIn

                    case .why:
                        dependency.why
                    }
                }
            }
            try expectEqual(
                rows: actual,
                try includedRows(of: table),
                what: "The module dependencies",
                header: table.header
            )
        }
    }
}

extension StatsWorld {
    /// A module that imports another.
    struct ModuleDependency {
        /// Its name.
        let module: String
        /// The other module's.
        let target: String
        /// As `TypeDependency.foundIn`.
        let foundIn: String
        /// As `TypeDependency.why`.
        let why: String
    }

    /// The dependencies `coupling` holds between two of `modules`.
    static func moduleDependencies(
        in coupling: SyntaxCouplingReport,
        modules: Set<String>
    ) -> [ModuleDependency] {
        var found = coupling.crossCheck.items.compactMap { item in
            switch item.detail {
            case .indexPair(let pair):
                ModuleDependency(
                    module: pair.fromModule,
                    target: pair.toModule,
                    foundIn: "the index only",
                    why: item.kind.rawValue
                )

            case .syntaxPair(let pair):
                ModuleDependency(
                    module: pair.fromModule,
                    target: pair.toModule,
                    foundIn: "the source only",
                    why: item.kind.rawValue
                )

            default:
                nil
            }
        }
        let differences = Set(found.map { [$0.module, $0.target] })
        for edge in coupling.moduleEdges where differences.contains([edge.fromModule, edge.toModule]) == false {
            found.append(ModuleDependency(module: edge.fromModule, target: edge.toModule, foundIn: "both", why: ""))
        }
        return found.filter { modules.isSuperset(of: [$0.module, $0.target]) }
            .sorted { ($0.module, $0.target) < ($1.module, $1.target) }
    }
}

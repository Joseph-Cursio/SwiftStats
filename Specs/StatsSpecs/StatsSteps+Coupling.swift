import Gherkin
@testable import SwiftStatsCore

/// Type dependencies, from the source and from the index (PRD §6.2, §7.6).
extension StatsSteps {
    /// The columns of `Then the type dependencies are:`.
    enum DependencyColumn: String, CaseIterable {
        /// The type that depends on another.
        case type
        /// The other one.
        case dependsOn = "depends on"
        /// Which reading found it.
        case foundIn = "found in"
        /// The difference's kind.
        case why
    }

    /// Defines the steps about type dependencies.
    static func defineCouplingSteps(in registry: inout StepRegistry<StatsWorld>) throws {
        try registry.define("SwiftStats compares the type dependencies with the index") { world, _ in
            world.typeDependencies = try await world.compareTypeDependencies()
        }
        try registry.define("the type dependencies are:") { world, context in
            let table = try context.dataTable()
            let columns = try checkedColumns(of: table, as: DependencyColumn.self)
            let actual = try world.require(world.typeDependencies).all.map { dependency in
                columns.map { column in
                    switch column {
                    case .type:
                        dependency.type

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
                what: "The type dependencies",
                header: table.header
            )
        }
        try registry.define("there are no type dependencies") { world, _ in
            let found = try world.require(world.typeDependencies).all.map { "\($0.type) -> \($0.target)" }
            try expect(found.isEmpty, "There are some: \(found.joined(separator: ", "))")
        }
        try registry.define("the type {word} names {int} types from outside the package") { world, context in
            let type = try text(context)
            guard let actual = try world.require(world.typeDependencies).outside[type] else {
                throw StepFailure("There is no type \(type).")
            }
            try expectEqual(
                [type, String(actual)],
                context.arguments.map(\.text),
                what: "The type, then how many it names"
            )
        }
    }
}

extension StatsWorld {
    /// What a When step found of the types each type depends on.
    struct TypeDependencies {
        /// Which of the package's modules imports which, by module, then by
        /// the module imported.
        let modules: [ModuleDependency]
        /// Every one, by type, then by the type depended on.
        let all: [TypeDependency]
        /// How many types from outside the package each type names, by path.
        let outside: [String: Int]
    }

    /// A type that names another.
    struct TypeDependency {
        /// Its path, without its module.
        let type: String
        /// The other type's.
        let target: String
        /// `both`, `the source only` or `the index only`.
        let foundIn: String
        /// The kind the report gives the difference; empty when both
        /// readings found it.
        let why: String
    }

    /// The type dependencies the report on the scenario's files holds.
    func compareTypeDependencies() async throws -> TypeDependencies {
        let package = DescribedPackage(name: "Package", targets: try describedTargets())
        let files = try requireFiles()
        let text = configurationText
        let report = try await OwnThread.run {
            let read = { (store: SnapshotStore, id: Int64) in try store.report(id: id) }
            return try Self.indexed(package: package, files: files, configuration: text, attaching: \.self, read: read)
        }
        guard let coupling = report.syntaxCoupling, coupling.crossCheck.notCompared == nil else {
            throw StepFailure("The report doesn't compare the two readings.")
        }
        var found = coupling.crossCheck.items.compactMap { item in
            switch item.detail {
            case .indexEdge(let edge):
                TypeDependency(
                    type: edge.source.typePath,
                    target: edge.target.typePath,
                    foundIn: "the index only",
                    why: item.kind.rawValue
                )

            case .syntaxEdge(let edge):
                TypeDependency(
                    type: edge.source.typePath,
                    target: edge.target.typePath,
                    foundIn: "the source only",
                    why: item.kind.rawValue
                )

            default:
                nil
            }
        }
        let differences = Set(found.map { [$0.type, $0.target] })
        // The cross-check leaves out the types under Tests/.
        let compared = coupling.types.filter { $0.isTest == false }
        let identities = Set(compared.map(\.identity))
        for edge in coupling.typeEdges where identities.isSuperset(of: [edge.source, edge.target]) {
            let (type, target) = (edge.source.typePath, edge.target.typePath)
            if differences.contains([type, target]) == false {
                found.append(TypeDependency(type: type, target: target, foundIn: "both", why: ""))
            }
        }
        return TypeDependencies(
            modules: Self.moduleDependencies(in: coupling, modules: Set(package.targets.map(\.name))),
            all: found.sorted { ($0.type, $0.target) < ($1.type, $1.target) },
            outside: Dictionary(
                compared.map { ($0.identity.typePath, $0.externalNameCount + $0.platformNameCount) },
                uniquingKeysWith: +
            )
        )
    }
}

import Foundation
import Gherkin
@testable import SwiftStatsCore

/// `.swiftstats.yml` and the signals' limits it sets (PRD §8, §10.1).
extension StatsSteps {
    /// The columns of a table of limits.
    enum LimitColumn: String, CaseIterable {
        /// The key, as `.swiftstats.yml` nests it: `signals.<signal>.<limit>`.
        case key
        /// The limit in force, `unset` when there is none.
        case value
    }

    /// Defines the steps about the configuration.
    static func defineConfigurationSteps(in registry: inout StepRegistry<StatsWorld>) throws {
        try registry.define("the configuration:") { world, context in
            try world.keep(context.docString().content, at: \.configurationText)
        }
        try registry.define("SwiftStats reads the configuration") { world, _ in
            world.configuration = try world.readConfiguration()
        }
        try registry.define("the limits include:") { world, context in
            let table = try context.dataTable()
            let columns = try checkedColumns(of: table, as: LimitColumn.self)
            let rows = try includedRows(of: table)
            let limits = try world.limits()
            let actual = try rows.map { row in
                guard let limit = limits.first(where: { $0.key == row[0] }) else {
                    throw StepFailure("No signal takes the limit \"\(row[0])\".")
                }
                return columns.map { $0 == .key ? limit.key : limit.value }
            }
            try expectEqual(rows: actual, rows, what: "The limits", header: table.header)
        }
        try registry.define("the limits are exactly:") { world, context in
            let table = try context.dataTable()
            let columns = try checkedColumns(of: table, as: LimitColumn.self)
            let actual = try world.limits().map { limit in columns.map { $0 == .key ? limit.key : limit.value } }
            try expectEqual(
                rows: actual,
                table.rows.dropFirst().sorted { $0[0] < $1[0] },
                what: "The limits, by key",
                header: table.header
            )
        }
        try registry.define("the configuration is refused with {string}") { world, context in
            switch try world.require(world.configuration) {
            case .read:
                throw StepFailure("The configuration is read, not refused.")

            case .refused(let reason):
                try expectEqual(reason, try text(context), what: "The reason")
            }
        }
    }
}

extension StatsWorld {
    /// `limit` as a person writes it: a whole number with no decimal point.
    private static func text(_ limit: Double) -> String {
        Int(exactly: limit).map(String.init) ?? String(limit)
    }

    /// Every limit a signal takes, by key, as the configuration leaves it.
    func limits() throws -> [(key: String, value: String)] {
        guard case .read(let configuration) = try require(configuration) else {
            throw StepFailure("The configuration is refused, so it sets no limits.")
        }
        let signals = configuration.signals
        let ranked = SignalThresholds.rankedSignals.map { signal in
            (key: "signals.\(signal).threshold", value: Self.text(signals.percent(for: signal)))
        }
        let limited = SignalThresholds.limitKinds.flatMap { signal, kinds in
            kinds.keys.map { name in
                (
                    key: "signals.\(signal).\(name)",
                    value: signals.limit(name, of: signal).map(Self.text) ?? "unset"
                )
            }
        }
        return (ranked + limited).sorted { $0.key < $1.key }
    }
}

//
//  ProbeOptions.swift
//  coupling-probe
//
//  The probe's command line: the package root, the platform table, the one
//  `MetricsOptions` setting a scan takes from `.swiftlint.yml`, and where
//  the JSON goes.
//

/// The parsed command line.
struct ProbeOptions {
    /// The usage line, printed with any argument error.
    static let usage = "usage: coupling-probe <package root> [--table <PlatformTable.json>] "
        + "[--ignores-case-statements] [--output <file>]\n"
        + "       coupling-probe sites <positions.json> [--output <file>]\n"
        + "       coupling-probe spans <files.json> [--output <file>]"

    /// The package to describe and analyse.
    let root: String
    /// An explicit `PlatformTable.json`; nil to use the bundle beside the probe.
    let tablePath: String?
    /// `complexity.swiftLintIgnoresCaseStatements`, as the scan's `metrics` records it.
    let ignoresCaseStatements: Bool
    /// Where the JSON goes; nil for standard output.
    let outputPath: String?

    /// Parses `arguments` (without the program name).
    init(arguments: [String]) throws {
        var givenRoot: String?
        var givenTable: String?
        var givenIgnores = false
        var givenOutput: String?
        var remaining = arguments[...]
        while let argument = remaining.popFirst() {
            switch argument {
            case "--table":
                givenTable = try Self.value(after: argument, in: &remaining)

            case "--ignores-case-statements":
                givenIgnores = true

            case "--output":
                givenOutput = try Self.value(after: argument, in: &remaining)

            default:
                guard givenRoot == nil, argument.hasPrefix("-") == false else {
                    throw ProbeFailure(message: "unexpected argument \(argument)\n\(Self.usage)")
                }
                givenRoot = argument
            }
        }
        guard let givenRoot else {
            throw ProbeFailure(message: Self.usage)
        }
        root = givenRoot
        tablePath = givenTable
        ignoresCaseStatements = givenIgnores
        outputPath = givenOutput
    }

    /// The value that follows `flag`.
    private static func value(after flag: String, in remaining: inout ArraySlice<String>) throws -> String {
        guard let value = remaining.popFirst() else {
            throw ProbeFailure(message: "\(flag) needs a value\n\(usage)")
        }
        return value
    }
}

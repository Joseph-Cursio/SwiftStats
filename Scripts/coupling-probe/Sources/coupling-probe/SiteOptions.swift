//
//  SiteOptions.swift
//  coupling-probe
//
//  The sites mode's command line: `coupling-probe sites <positions.json>
//  [--output <file>]`.
//

/// The parsed command line of the sites mode.
struct SiteOptions {
    /// The usage line, printed with any argument error.
    static let usage = "usage: coupling-probe sites <positions.json> [--output <file>]"

    /// The request to read.
    let requestPath: String
    /// Where the JSON goes; nil for standard output.
    let outputPath: String?

    /// Parses `arguments`, without the program name and the word `sites`.
    init(arguments: [String]) throws {
        var givenRequest: String?
        var givenOutput: String?
        var remaining = arguments[...]
        while let argument = remaining.popFirst() {
            if argument == "--output" {
                guard let value = remaining.popFirst() else {
                    throw ProbeFailure(message: "--output needs a value\n\(Self.usage)")
                }
                givenOutput = value
                continue
            }
            guard givenRequest == nil, argument.hasPrefix("-") == false else {
                throw ProbeFailure(message: "unexpected argument \(argument)\n\(Self.usage)")
            }
            givenRequest = argument
        }
        guard let givenRequest else {
            throw ProbeFailure(message: Self.usage)
        }
        requestPath = givenRequest
        outputPath = givenOutput
    }
}

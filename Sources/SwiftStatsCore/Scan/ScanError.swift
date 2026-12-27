//
//  ScanError.swift
//  SwiftStatsCore
//
//  Errors that stop a scan outright. Problems with a single file are reported
//  as warnings in the scan output instead, so one bad file doesn't lose the
//  rest of the package.
//

/// A failure that prevents a scan from producing any output.
public enum ScanError: Error, Equatable, CustomStringConvertible {
    /// An external command exited non-zero: the command, its exit code and
    /// its standard error.
    case commandFailed(String, Int32, String)
    /// `.swiftstats.yml` could not be used: its path and the reason.
    case configurationInvalid(String, String)
    /// The scan's `syntaxCoupling` block doesn't fit the store's rows, which
    /// a fresh block is built through (M7b, design §7.2), for the reason
    /// given. The builder never makes such a block, so it is a SwiftStats
    /// bug, stopped here rather than at a later save.
    case couplingUnstorable(String)
    /// `swift package describe` output could not be decoded: the package
    /// path and the decoding error.
    case descriptionUnreadable(String, String)
    /// The export of a past commit could not be scanned: the reason, and the
    /// note of the files it lacks (`RefusedNames`), which may be the cause.
    case exportIncomplete(String, String)
    /// `scan --mutation` was refused before anything ran, for the reason
    /// given (M6).
    case mutationRefused(String)
    /// The given path is not a directory containing `Package.swift`.
    case notAPackage(String)

    /// An explanation for the command line, on one line unless a command
    /// that failed printed several. A failed command is one Markdown code
    /// span (`MarkdownCode.span`, U15), and so is each line it printed,
    /// since a collector's failure reason holds this text and the reports
    /// show it.
    public var description: String {
        switch self {
        case let .commandFailed(command, status, message):
            return MarkdownCode.span(command) + " exited with status \(status): " + MarkdownCode.lines(message)
        case let .configurationInvalid(path, reason):
            return "\(path): \(reason)"
        case .couplingUnstorable(let reason):
            return "the scan's syntax coupling doesn't fit the store's rows: \(reason)"

        case let .descriptionUnreadable(path, reason):
            return "could not read SwiftPM's description of \(path): \(reason)"
        case let .exportIncomplete(reason, note):
            return "\(reason); the export \(note)"
        case .mutationRefused(let reason):
            return "scan --mutation: \(reason)"
        case .notAPackage(let path):
            return "\(path) does not contain a Package.swift"
        }
    }
}
